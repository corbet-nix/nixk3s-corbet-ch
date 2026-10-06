# SPDX-License-Identifier: MIT OR Apache-2.0
# Plain constructor arguments preserve the consumer module fixed point.
{
  usesCommonOption,
  workloads,
  commonStateWorkloads,
  volumeNameOf,
  sharedWithOf,
  backingKeyOf,
  physicalStateKeys,
  sharedStateKeys,
  backingsAllowed,
  backingChosen,
  secretFor,
  lib,
  namespace,
  catalogue,
  roots,
  root,
  probeShapesOf,
}:
let
  stateAssertions = lib.concatMap (
    x:
    let
      inherit (x)
        name
        w
        entry
        selected
        spec
        ;
      catalogued = lib.attrNames (entry.state or { });
      required = spec.requiredStateKeys x;
      allowed = spec.allowedStateKeys x;
      declared = lib.attrNames w.state;
      requiredOutsideAllowed = lib.filter (key: !(lib.elem key allowed)) required;
      allowedOutsideCatalogue = lib.filter (key: !(lib.elem key catalogued)) allowed;
      missing = lib.filter (key: !(lib.elem key declared)) required;
      unknown = lib.filter (key: !(lib.elem key catalogued)) declared;
      forbidden = lib.filter (key: lib.elem key catalogued && !(lib.elem key allowed)) declared;
      shared = lib.filter (key: (sharedWithOf w key) != null) declared;
      badTargets = lib.filter (
        key:
        let
          target = sharedWithOf w key;
        in
        target == key
        || !(lib.elem target declared)
        || (lib.elem target declared && (sharedWithOf w target) != null)
      ) shared;
      physical = physicalStateKeys w;
      membersOf = root: lib.filter (key: backingKeyOf w key == root) declared;
      sharedGroups = lib.filter (root: lib.length (membersOf root) > 1) physical;
      incompleteGroups = lib.filter (
        root:
        lib.any (
          key: (w.state.${key}.subPath or null) == null || (w.state.${key}.mountOrder or null) == null
        ) (membersOf root)
      ) sharedGroups;
      completeGroups = lib.filter (root: !(lib.elem root incompleteGroups)) sharedGroups;
      duplicateSubPaths = lib.filter (
        root:
        let
          paths = map (key: w.state.${key}.subPath) (membersOf root);
        in
        lib.length paths != lib.length (lib.unique paths)
      ) completeGroups;
      duplicateMountOrders = lib.filter (
        root:
        let
          orders = map (key: w.state.${key}.mountOrder) (membersOf root);
        in
        lib.length orders != lib.length (lib.unique orders)
      ) completeGroups;
      cleanSubPath =
        path:
        path != ""
        && !(lib.hasPrefix "/" path)
        && lib.all (part: part != "" && part != "." && part != "..") (lib.splitString "/" path);
      badSubPaths = lib.filter (
        key:
        let
          path = w.state.${key}.subPath or null;
        in
        path != null && !(cleanSubPath path)
      ) declared;
      sharedWithPhysicalFields = lib.filter (
        key:
        let
          backing = w.state.${key};
        in
        lib.any (b: b) [
          ((backing.claim or null) != null)
          ((backing.hostPath or null) != null)
          ((backing.configMap or null) != null)
          ((backing.secret or null) != null)
          (backing.emptyDir or false)
          ((backing.volumeName or null) != null)
          ((backing.ownership or "site-curated") != "site-curated")
        ]
      ) shared;
      showKeys = keys: lib.concatMapStringsSep ", " (key: "`${key}`") keys;
    in
    [
      {
        assertion = requiredOutsideAllowed == [ ];
        message =
          "${namespace}: root `${x.root}` marks ${showKeys requiredOutsideAllowed} as required "
          + "state for `${selected}` but not allowed state. `requiredStateKeys` must be a subset "
          + "of `allowedStateKeys`; otherwise no declaration can satisfy the root contract.";
      }
      {
        assertion = allowedOutsideCatalogue == [ ];
        message =
          "${namespace}: root `${x.root}` allows ${showKeys allowedOutsideCatalogue} as state for "
          + "`${selected}`, but the catalogue does not name those directories. `allowedStateKeys` "
          + "must be a subset of the catalogue's state keys.";
      }
      {
        assertion = missing == [ ];
        message =
          "${namespace}: workload `${name}` must back every directory it writes that this root "
          + "marks required, and is missing ${showKeys missing}. Required: "
          + (if required == [ ] then "none" else showKeys required)
          + ".";
      }
      {
        assertion = unknown == [ ];
        message =
          "${namespace}: workload `${name}` must back every directory it writes using catalogue "
          + "keys, and declares unknown state ${showKeys unknown}. Catalogued: "
          + (if catalogued == [ ] then "none" else showKeys catalogued)
          + ".";
      }
      {
        assertion = forbidden == [ ];
        message =
          "${namespace}: workload `${name}` declares ${showKeys forbidden}, which is catalogued "
          + "state for `${selected}` but forbidden for this declaration by `allowedStateKeys`. "
          + "Allowed here: "
          + (if allowed == [ ] then "none" else showKeys allowed)
          + ".";
      }
      {
        assertion = lib.all (
          backing:
          lib.length (
            lib.filter (b: b) [
              ((backing.claim or null) != null)
              ((backing.hostPath or null) != null)
              ((backing.configMap or null) != null)
              ((backing.secret or null) != null)
              (backing.emptyDir or false)
            ]
          ) == 1
        ) (map (key: w.state.${key}) physical);
        message =
          "${namespace}: workload `${name}` must back each directory with EXACTLY ONE of a claim, "
          + "a node path, a ConfigMap, a Secret or a scratch directory -- never several and never "
          + "none. A directory with no backing is a pod's own filesystem, which is discarded on "
          + "exactly the restart that state exists to survive.";
      }
      {
        assertion = badTargets == [ ];
        message =
          "${namespace}: workload `${name}` shares ${showKeys badTargets} with an unknown, "
          + "self-referential, or itself-shared state key. `sharedWith` must point directly to "
          + "one declared catalogue key that owns the physical backing.";
      }
      {
        assertion = sharedWithPhysicalFields == [ ];
        message =
          "${namespace}: workload `${name}` gives ${showKeys sharedWithPhysicalFields} both a "
          + "`sharedWith` target and physical volume properties. Only the target owns the "
          + "backing, volume name and ownership; the shared key owns its mount subPath.";
      }
      {
        assertion = incompleteGroups == [ ];
        message =
          "${namespace}: workload `${name}` shares a physical volume without giving every "
          + "member both `subPath` and `mountOrder`. Both are required so no mount exposes the "
          + "backing root and a live pod's mount order can be preserved exactly.";
      }
      {
        assertion = duplicateSubPaths == [ ];
        message =
          "${namespace}: workload `${name}` maps two catalogue directories onto the same "
          + "subPath of one physical volume. One directory would silently contain the other's "
          + "data.";
      }
      {
        assertion = duplicateMountOrders == [ ];
        message =
          "${namespace}: workload `${name}` gives two directories on one physical volume the "
          + "same `mountOrder`. Their rendered order would then depend on attribute names rather "
          + "than on the declaration.";
      }
      {
        assertion = badSubPaths == [ ];
        message =
          "${namespace}: workload `${name}` gives ${showKeys badSubPaths} an unsafe `subPath`. "
          + "A subPath is relative to its backing and may contain neither empty, `.` nor `..` "
          + "segments.";
      }
      {
        # A rename is per PHYSICAL volume. Shared semantic directories intentionally resolve to
        # one name; two physical roots doing so still means one silently wins.
        assertion =
          let
            names = map (k: volumeNameOf x k) physical;
          in
          lib.length (lib.unique names) == lib.length names;
        message =
          "${namespace}: workload `${name}` renames two directories onto one volume name. One of "
          + "them would simply not be mounted, and which one is an accident of attribute order.";
      }
      {
        # THE CATALOGUE'S OWN SHORTLIST. Five backings exist; a catalogue that names fewer is
        # saying this software cannot survive the others, and the refused one is refused rather
        # than merely discouraged.
        assertion = lib.all (
          key:
          let
            chosen = backingChosen w.state.${backingKeyOf w key};
          in
          chosen == null || lib.elem chosen (backingsAllowed entry key)
        ) (sharedStateKeys entry w);
        message =
          "${namespace}: workload `${name}` backs a directory with something `${selected}` "
          + "does not accept for it. The catalogue names what this software's data can live on, "
          + "and the rest are not a worse choice, they are a silent one -- a scratch directory "
          + "under a database is discarded on exactly the restart that state exists to survive.";
      }
      {
        # The catalogue's half of an ownership decision: a directory it says GROWS must never be
        # chowned recursively on every pod start, because that cost scales with the tree and the
        # tree is the thing that keeps getting bigger.
        assertion = lib.all (
          key:
          !(
            (entry.state.${key}.grows or false)
            && (w.state.${backingKeyOf w key}.ownership or "site-curated") == "kubelet"
          )
        ) (sharedStateKeys entry w);
        message =
          "${namespace}: workload `${name}` asks the kubelet to own a directory the catalogue says "
          + "GROWS. That means chowning it recursively on every single pod start, over a tree "
          + "whose whole purpose is to keep getting bigger -- and on a path somebody curates "
          + "outside the cluster it destroys ownership that was set there deliberately.";
      }
    ]
  ) commonStateWorkloads;

  # A budget is an override of something, so there has to be something. Budgeting a probe the
  # software does not warrant is the same class of mistake as backing a directory it does not
  # write: the attribute would be silently dropped on the way to the manifest, and the declaration
  # would go on saying something the cluster never heard.
  probeAssertions = lib.concatMap (
    x:
    let
      inherit (x)
        name
        w
        entry
        selected
        ;
      shapes = probeShapesOf entry;
      stray = lib.subtractLists (lib.attrNames shapes) (lib.attrNames w.probes);
    in
    [
      {
        assertion = stray == [ ];
        message =
          "${namespace}: workload `${name}` budgets "
          + lib.concatMapStringsSep ", " (k: "`${k}`") stray
          + ", which `${selected}` does not warrant. It warrants: "
          + (
            if shapes == { } then
              "no probes at all"
            else
              lib.concatMapStringsSep ", " (k: "`${k}`") (lib.attrNames shapes)
          )
          + ". A budget for a probe that is never rendered is a number nothing reads.";
      }
    ]
  ) workloads;

  # Both directions, because both are real mistakes. A workload that reads credentials and names
  # no Secret starts without them and fails later, further from the cause; a workload that reads
  # none and names one has a reference nothing consumes, which is a typo wearing a declaration's
  # clothes.
  credentialAssertions = lib.concatMap (
    x:
    let
      inherit (x)
        name
        w
        entry
        selected
        ;
      vars = entry.credentials or [ ];
      reads = vars != [ ];
      named = w.credentials.secret != null || w.credentials.secrets != { };
      uncovered = lib.filter (v: secretFor w v == null) vars;
      stray = lib.subtractLists vars (
        lib.unique (lib.attrNames w.credentials.keys ++ lib.attrNames w.credentials.secrets)
      );
    in
    [
      {
        assertion = if reads then uncovered == [ ] else !named;
        message =
          if reads then
            "${namespace}: workload `${name}` reads "
            + lib.concatMapStringsSep ", " (v: "`${v}`") uncovered
            + " from its environment and names no Secret to deliver "
            + (if lib.length uncovered == 1 then "it" else "them")
            + ". This repository cannot carry their content, so the Secret's NAME is the one half "
            + "a declaration owes -- as `credentials.secret` for all of them, or "
            + "`credentials.secrets.<VARIABLE>` for one that comes from somewhere else."
          else
            "${namespace}: workload `${name}` names a Secret, and `${selected}` reads no "
            + "credential from its environment. A reference nothing consumes is a typo, not a "
            + "declaration.";
      }
      {
        assertion = stray == [ ];
        message =
          "${namespace}: workload `${name}` maps a key for "
          + lib.concatMapStringsSep ", " (v: "`${v}`") stray
          + ", which `${selected}` does not read. A key mapping renames the KEY inside the "
          + "Secret for a variable the software already looks in; it cannot invent the variable.";
      }
    ]
  ) (lib.filter (x: usesCommonOption x.spec "credentials") workloads);

  # ONE OF THE TWO WAYS OF SAYING WHAT RUNS, and exactly one. Neither is a default anybody could
  # supply: a catalogue naming a version would be guessing at somebody else's cluster, and a
  # workload with no reference at all is one nothing can start.
  imageAssertions = lib.concatMap (
    x:
    let
      inherit (x)
        name
        w
        entry
        selected
        ;
    in
    [
      {
        assertion = w.image != null || w.version != null;
        message =
          "${namespace}: workload `${name}` says neither which version it runs nor a whole image "
          + "reference. One of them decides what starts, and there is no third place for that to "
          + "come from.";
      }
      {
        # The catalogue's half of the same question, checked so the failure is this sentence
        # rather than a coercion error thrown while building a tag out of null.
        assertion = (entry.image or null) != null || w.image != null;
        message =
          "${namespace}: workload `${name}` runs `${selected}`, which nobody publishes an "
          + "image for -- the catalogue holds a build recipe rather than a repository, so a "
          + "version has nothing to be a tag OF. This declaration must carry a whole image "
          + "reference, for a container somebody built.";
      }
    ]
  ) workloads;

  # IDLING IS A CORRECTNESS QUESTION, not a preference, which is why this refuses rather than
  # warns. A catalogue says a workload is unsafe to idle when it has work that happens while nobody
  # is looking -- a timer, a queue, a directory watch. Scaling that to zero does not make it slow,
  # it makes it silently not happen.
  # THE CATALOGUE SAYS HOW LOUD, AND WHY. Two repositories disagreed about idle-safety and both
  # were right for their own software: one refuses it, one warns. Centralising on a single fixed
  # message would have made that a coin-toss and thrown away the better sentence -- the guard that
  # reads "the request that would have woken it is the request that was supposed to be delivered"
  # tells somebody what went wrong; "idle whatever fronts it instead" tells them a rule.
  #
  # So a catalogue may state a severity, and may state the reason in its own words. The factory
  # owns the CHECK; the catalogue owns how hard it bites and what it says about this software.
in
{
  inherit
    stateAssertions
    probeAssertions
    credentialAssertions
    imageAssertions
    ;
}
