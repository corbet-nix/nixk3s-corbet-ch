# SPDX-License-Identifier: MIT OR Apache-2.0
# Plain constructor arguments preserve the consumer module fixed point.
{
  usesCommonOption,
  workloads,
  commonStateWorkloads,
  volumeNameOf,
  physicalStateKeys,
  digits,
  isAddress,
  severityOf,
  withBecause,
  lib,
  namespace,
  catalogue,
  root,
}:
let
  identityAssertions = lib.concatMap (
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
        # ONLY when there is no environment path for the role to arrive by. An image that starts
        # as root AND reads its ids from the environment is the ordinary drop-privileges pattern:
        # it needs uid 0 to do its setup and then becomes the role it was handed. That is not a
        # contradiction, it is how the role gets used. The contradiction is a root-start image
        # with NO such variable, where the role reaches nothing at all.
        assertion =
          !((entry.rootStart or false) && w.identity != null && (entry.identityEnv or null) == null);
        message =
          "${namespace}: workload `${name}` names the identity `${toString w.identity}`, and "
          + "`${selected}` can only START as uid 0 with no variable to read a role from. The "
          + "role would be ignored rather than applied, which is worse than refusing it: somebody "
          + "would believe this pod was unprivileged.";
      }
      {
        assertion = (entry.identityEnv or null) == null || w.identity != null;
        message =
          "${namespace}: workload `${name}` runs software that reads its own user and group ids "
          + "from its environment, and no identity is named for it to read. It would start as "
          + "whatever the image's own USER is, while this declaration looks like it decided.";
      }
    ]
  ) workloads;

  # ── The other containers, refused in both directions ─────────────────────────────────────────
  containerAssertions = lib.concatMap (
    x:
    let
      inherit (x)
        name
        w
        entry
        selected
        ;
      comps = entry.companions or { };
      inits = entry.init or [ ];
      ownImage = c: (c.image or null) != null;

      compsOwn = lib.attrNames (lib.filterAttrs (_: ownImage) comps);
      compsShared = lib.attrNames (lib.filterAttrs (_: c: !(ownImage c)) comps);
      initsOwn = map (c: c.name) (lib.filter ownImage inits);
      initsShared = map (c: c.name) (lib.filter (c: !(ownImage c)) inits);

      missingCompImage = lib.subtractLists (lib.attrNames w.companionImages) compsOwn;
      strayCompImage = lib.subtractLists compsOwn (lib.attrNames w.companionImages);
      missingInitImage = lib.subtractLists (lib.attrNames w.initImages) initsOwn;
      strayInitImage = lib.subtractLists initsOwn (lib.attrNames w.initImages);
      straySizing =
        if usesCommonOption x.spec "companionResources" then
          lib.subtractLists (lib.attrNames comps) (lib.attrNames w.companionResources)
        else
          [ ];

      initNames = map (c: c.name) inits;
      podNames = [
        (if w.objectName != null then w.objectName else name)
      ]
      ++ lib.attrNames comps
      ++ initNames;
    in
    [
      {
        assertion = missingCompImage == [ ] && missingInitImage == [ ];
        message =
          "${namespace}: workload `${name}` has containers that run an image of their own ("
          + lib.concatMapStringsSep ", " (k: "`${k}`") (missingCompImage ++ missingInitImage)
          + ") and no reference was given for "
          + (if lib.length (missingCompImage ++ missingInitImage) == 1 then "it" else "them")
          + ". The catalogue holds the repository; which BUILD of it runs is a deployment's, "
          + "exactly as it is for the application's own image -- and the fallback is the bare "
          + "untagged repository, which is two syncs of one rendered tree running different code.";
      }
      {
        assertion = strayCompImage == [ ] && strayInitImage == [ ];
        message =
          "${namespace}: workload `${name}` gives an image for "
          + lib.concatMapStringsSep ", " (k: "`${k}`") (strayCompImage ++ strayInitImage)
          + ", which is not a container of `${selected}` that runs an image of its own. A "
          + "container that shares the application's installation shares its image; a name that "
          + "is neither is a typo, and a typo here renders a container nobody declared.";
      }
      {
        assertion = straySizing == [ ];
        message =
          "${namespace}: workload `${name}` sizes "
          + lib.concatMapStringsSep ", " (k: "`${k}`") straySizing
          + ", which is not a container of `${selected}`. A request against a container "
          + "that does not exist is a number the scheduler never sees, in a declaration that "
          + "reads as though somebody had measured it.";
      }
      {
        # The kubelet keys containers by name and so does every overlay written against them.
        assertion = lib.length (lib.unique podNames) == lib.length podNames;
        message =
          "${namespace}: workload `${name}` has two containers of one name in a single pod ("
          + lib.concatStringsSep ", " podNames
          + "). The kubelet keys them by name, so that is one container that runs and one that "
          + "quietly does not.";
      }
    ]
  ) workloads;

  # A RENAMED VOLUME MUST STILL BE A NAME. `volumeName` exists to match what a live object already
  # calls a volume, and that name is an RFC 1123 DNS label. Anything else renders perfectly and is
  # rejected by the API server at apply time, which is the worst place to find out.
  isDnsLabel =
    n: n != "" && lib.stringLength n <= 63 && builtins.match "[a-z0-9]([-a-z0-9]*[a-z0-9])?" n != null;

  volumeNameAssertions = lib.concatMap (
    x:
    let
      inherit (x) name w;
      bad = lib.filter (k: !(isDnsLabel (volumeNameOf x k))) (physicalStateKeys w);
    in
    [
      {
        assertion = bad == [ ];
        message =
          "${namespace}: workload `${name}` renames "
          + lib.concatMapStringsSep ", " (k: "`${k}` to `${volumeNameOf x k}`") bad
          + ", which Kubernetes will not accept as a name -- lowercase letters, digits and dashes, "
          + "starting and ending with a letter or a digit. This renders and then fails at apply.";
      }
    ]
  ) commonStateWorkloads;

  # WHAT IT ASKS OF WHOEVER REACHES IT, against how far it is published. The same shape as the idle
  # guard: a catalogue fact crossed with a declaration's choice. Software that authenticates nobody,
  # published, is readable and rewritable by whoever finds it -- and an exposure class is a property
  # of the WORKLOAD, so there is no publishing half of it and no port to publish on its own.
  authUnsafe = x: !(authenticatesOf x.entry) && (x.w.exposure or "internal") == "public";

  authenticatesOf =
    entry:
    let
      v = entry.authenticates or true;
    in
    if lib.isAttrs v then (v.authenticates or true) else v;

  authMessage =
    x:
    withBecause x.entry "authenticates" (
      "${namespace}: workload `${x.name}` is declared `public`, and `${x.selected}` asks "
      + "nobody for anything -- there is no login on it at all, so whoever reaches it can read "
      + "and rewrite everything in it."
    );

  authAssertions = map (x: {
    assertion = !(authUnsafe x);
    message = authMessage x;
  }) (lib.filter (x: severityOf x.entry "authenticates" "refuse" == "refuse") workloads);

  authWarnings = map (x: {
    when = authUnsafe x;
    message = authMessage x;
  }) (lib.filter (x: severityOf x.entry "authenticates" "refuse" == "warn") workloads);

  # TWO COPIES OF A SINGLE WRITER IS NOT A SCALING DECISION. The catalogue knows whether the
  # software tolerates it; nothing about one cluster's load changes the answer.
  replicaAssertions = lib.concatMap (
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
        assertion = w.replicas == null || w.replicas <= 1 || !(entry.singleWriter or false);
        message =
          "${namespace}: workload `${name}` asks for ${toString w.replicas} copies, and "
          + "`${selected}` is catalogued as a single writer -- it holds a store that exactly "
          + "one process may have open. A second copy does not share the load, it corrupts the "
          + "store, and the symptom arrives long after the change that caused it.";
      }
    ]
  ) workloads;

  # A public URL nothing reads is not harmless -- it is somebody believing they configured a link
  # base. The catalogue decides whether this software has one to configure.
  publicUrlAssertions = lib.concatMap (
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
        assertion = w.publicUrl == null || (entry.selfUrlEnv or null) != null;
        message =
          "${namespace}: workload `${name}` is given a public URL, and `${selected}` reads no "
          + "variable to carry one. Nothing would consume it, so nothing would go wrong visibly -- "
          + "which is the whole reason this is an error rather than an unused value.";
      }
      {
        # The other direction, and the one that actually breaks things. Software that generates
        # links to itself and has not been told what it is called generates wrong ones: a
        # confirmation mail nobody can follow, a redirect to localhost.
        assertion = (entry.selfUrlEnv or null) == null || w.publicUrl != null;
        message =
          "${namespace}: workload `${name}` generates links to itself and has not been told what "
          + "it is called. It will generate them anyway, from whatever it can guess -- which is how "
          + "a confirmation mail arrives pointing at a host nobody can reach.";
      }
      {
        # A URL is a name. The same argument as `requires`, for the same reason.
        assertion = w.publicUrl == null || !isAddress w.publicUrl;
        message =
          "${namespace}: workload `${name}` is told it lives at a literal ADDRESS. Every link it "
          + "generates would carry that number, into mails and bookmarks that outlive the lease on "
          + "it.";
      }
    ]
  ) workloads;

  # A namespace outlives every workload in it, so exactly one thing may own it. Two anchors is not
  # a merge, it is two Namespace objects the delivery controller will fight over.
in
{
  inherit
    identityAssertions
    containerAssertions
    volumeNameAssertions
    authAssertions
    authWarnings
    replicaAssertions
    publicUrlAssertions
    ;
}
