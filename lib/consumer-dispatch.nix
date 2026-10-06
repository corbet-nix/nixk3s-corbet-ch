# SPDX-License-Identifier: MIT OR Apache-2.0
# Plain constructor arguments preserve the consumer module fixed point.
{
  originOptionPathText,
  platform,
  rootSpecs,
  usesCommonOption,
  allWorkloads,
  isKind,
  workloads,
  manifestWorkloads,
  renderNameOf,
  lib,
  namespace,
  catalogue,
  root,
}:
let
  anchorAssertions =
    let
      # Only the grammar can stamp a Namespace with prune protection. Dispatch assertions below
      # refuse this flag on the other kinds; do not let those invalid declarations count as owners
      # while collecting the cross-root uniqueness guard.
      anchors = lib.filter (x: x.spec.createNamespaceOf x) workloads;
      byNs = lib.groupBy (x: x.spec.namespaceOf x) anchors;
    in
    lib.mapAttrsToList (ns: xs: {
      assertion = lib.length xs == 1;
      message =
        "${namespace}: namespace `${ns}` is anchored by ${toString (lib.length xs)} workloads ("
        + lib.concatMapStringsSep ", " (x: "`${x.name}`") xs
        + "). Exactly one workload may create a namespace.";
    }) byNs;

  slotAssertions =
    let
      claimed = lib.filter (x: (x.w.slot or null) != null) allWorkloads;
      bySlot = lib.groupBy (x: toString x.w.slot) claimed;
    in
    lib.mapAttrsToList (slot: xs: {
      assertion = lib.length xs == 1;
      message =
        "${namespace}: slot ${slot} is claimed by ${toString (lib.length xs)} workloads ("
        + lib.concatMapStringsSep ", " (x: "`${x.name}`") xs
        + "). A slot is one identity in several address spaces at once; two workloads on one "
        + "number is two workloads on one address.";
    }) bySlot;

  # ── Root and rendering-kind dispatch ────────────────────────────────────────────────────────
  #
  # These are factory invariants, before any domain-specific interlock. A callback returning a
  # misspelt kind must fail with a sentence rather than silently putting the declaration in no
  # partition; an app carrying whole manifests must not render two competing copies; and a direct
  # manifest may not create a Namespace because this lower-level renderer cannot stamp the
  # grammar's prune protection on it.
  showKind = kind: if lib.isString kind then kind else "<${builtins.typeOf kind}>";

  dispatchAssertions = lib.concatMap (x: [
    {
      assertion =
        lib.isString x.kind
        && lib.elem x.kind [
          "app"
          "manifest"
          "reference"
        ];
      message =
        "${namespace}: `${x.root}.${x.name}` dispatches catalogue entry `${x.selected}` to "
        + "unknown rendering kind `${showKind x.kind}`. The kinds are `app`, `manifest`, and "
        + "`reference`; an unknown kind renders nothing and is therefore refused.";
    }
    {
      assertion = !(isKind "app" x) || x.spec.manifestsOf x == [ ];
      message =
        "${namespace}: `${x.root}.${x.name}` is rendered in full by the app grammar and also "
        + "carries whole manifests. That is two authorities for the same workload; put extra "
        + "objects in the grammar's countable `raw` hatch instead.";
    }
    {
      assertion = !(isKind "reference" x) || x.spec.manifestsOf x == [ ];
      message =
        "${namespace}: `${x.root}.${x.name}` is a reference and carries manifests. A reference "
        + "exists precisely because this environment does not deliver it, so rendering objects "
        + "under that declaration would contradict its catalogue kind.";
    }
    {
      assertion = !(isKind "manifest" x || isKind "reference" x) || !(x.spec.createNamespaceOf x);
      message =
        "${namespace}: `${x.root}.${x.name}` is a `${showKind x.kind}` delivery and tries to create "
        + "namespace `${x.spec.namespaceOf x}`. A non-grammar renderer cannot stamp the grammar's "
        + "prune protection on a Namespace -- and a reference renders no object at all. Anchor "
        + "the namespace through a grammar app or tenancy instead.";
    }
  ]) allWorkloads;

  declarationNameAssertions =
    let
      byName = lib.groupBy (x: x.name) allWorkloads;
    in
    lib.mapAttrsToList (name: xs: {
      assertion = lib.length xs == 1;
      message =
        "${namespace}: declaration name `${name}` appears in more than one root ("
        + lib.concatMapStringsSep ", " (x: "`${x.root}`") xs
        + "). Roots are user-facing catalogue tables, not separate Kubernetes name scopes; one "
        + "name would overwrite another Application.";
    }) byName;

  renderedWorkloads = workloads ++ lib.filter (x: x.spec.manifestsOf x != [ ]) manifestWorkloads;
  renderNameAssertions =
    let
      byName = lib.groupBy renderNameOf renderedWorkloads;
    in
    lib.mapAttrsToList (name: xs: {
      assertion = lib.length xs == 1;
      message =
        "${namespace}: rendered name `${name}` is produced by more than one declaration ("
        + lib.concatMapStringsSep ", " (x: "`${x.root}.${x.name}`") xs
        + "). A grammar app and a manifest Application cannot own one Argo CD identity.";
    }) byName;

  # The grammar keeps its module key at the declaration name while `app.name` may adopt a live
  # object name. Direct Applications are keyed by the resolved name. Check that module-key space
  # separately from rendered identity: otherwise `applications.web` from each route can merge into
  # one malformed Application even when the two objects' resolved names differ.
  applicationKeyOf = x: if isKind "app" x then x.name else renderNameOf x;
  applicationKeyAssertions =
    let
      byName = lib.groupBy applicationKeyOf renderedWorkloads;
    in
    lib.mapAttrsToList (name: xs: {
      assertion = lib.length xs == 1;
      message =
        "${namespace}: Application option key `${name}` is produced by more than one declaration ("
        + lib.concatMapStringsSep ", " (x: "`${x.root}.${x.name}`") xs
        + "). Grammar Applications keep the declaration key even when `nameOf` resolves their "
        + "object name; a direct Application may not merge into that module subtree.";
    }) byName;

  rootAssertions = lib.concatLists (
    lib.mapAttrsToList (
      rootName: spec: spec.assertions (lib.filter (x: x.root == rootName) allWorkloads)
    ) rootSpecs
  );

  rootWarnings = lib.concatLists (
    lib.mapAttrsToList (
      rootName: spec: spec.warnings (lib.filter (x: x.root == rootName) allWorkloads)
    ) rootSpecs
  );

  dispatchWarnings = map (x: {
    when = x.spec.manifestsOf x == [ ];
    message =
      "${namespace}: `${x.root}.${x.name}` is a manifest delivery with no manifests, so this "
      + "factory renders no Application for it. That is correct only when another module in the "
      + "same environment delivers the object; the declaration remains available to interlocks.";
  }) manifestWorkloads;

  # A warning is `{ when; message; }` — the renderer decides whether to print it, so the condition
  # travels with the text rather than being applied here.
  builtinWarnings = lib.concatMap (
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
        when = usesCommonOption x.spec "wake" && w.scaling == "scale-to-zero" && w.wake == null;
        message =
          "${namespace}: workload `${name}` is declared scale-to-zero with no wake front, so "
          + "nothing brings it back. At zero replicas that is not an idle workload, it is an "
          + "unreachable one.";
      }
      {
        # A container that asks for nothing is SCHEDULED as though it were free, which is how a
        # node ends up oversubscribed by workloads that each looked small. Nothing fills it in:
        # a number nobody measured is worse than an honest absence, and this keeps the absence
        # countable instead of invisible.
        when =
          usesCommonOption x.spec "resources"
          && w.resources.cpuRequest == null
          && w.resources.memoryRequest == null;
        message =
          "${namespace}: workload `${name}` asks for no CPU or memory, so the scheduler places it "
          + "as if it cost nothing. Nothing here fills that in -- a number nobody measured would "
          + "be a guess the scheduler then treats as a measurement.";
      }
      {
        when = usesCommonOption x.spec "image" && w.image != null;
        message =
          "${namespace}: workload `${name}` carries a whole image reference, so the `version` "
          + "beside it now chooses nothing -- the reference decides what runs. Keep them agreeing "
          + "anyway: the version is what a reader looks at, and a stale one is a reader misled by "
          + "a declaration that is technically correct.";
      }
      {
        when = (w.slot or null) != null && platform.origin == null;
        message =
          "${namespace}: workload `${name}` claims slot ${toString (w.slot or null)}, and "
          + "`${originOptionPathText}` is unset — so the number is checked for "
          + "collisions inside this repository and by nothing for which RANGE it may come from.";
      }
      {
        when = usesCommonOption x.spec "harden" && !w.harden && ((entry.hardening or null) != null);
        message =
          "${namespace}: workload `${name}` renders no securityContext, and `${selected}` is "
          + "catalogued with hardening classes it tolerates. The pod is therefore looser than the "
          + "software requires. That is a legitimate ADOPTION position — a live pod acquires these "
          + "fields by being replaced — and it is not a resting place.";
      }
    ]
  ) workloads;

  # ── The declaration's own vocabulary ─────────────────────────────────────────────────────────

  # The BUDGET half of a probe. Every field is `null` by default and `null` means "the
  # catalogue's", so a declaration states only the numbers it is actually changing and a reader can
  # tell the two apart. Which endpoint is probed, on which port, is NOT here: that is what the
  # probe asks, and what software answers on does not vary by cluster.
in
{
  inherit
    anchorAssertions
    slotAssertions
    dispatchAssertions
    declarationNameAssertions
    renderNameAssertions
    applicationKeyAssertions
    rootAssertions
    rootWarnings
    dispatchWarnings
    builtinWarnings
    ;
}
