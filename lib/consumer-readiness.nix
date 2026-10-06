# SPDX-License-Identifier: MIT OR Apache-2.0
# Plain constructor arguments preserve the consumer module fixed point.
{
  workloads,
  commonStateWorkloads,
  backingKeyOf,
  renderedVolumeNameOf,
  sharedStateKeys,
  isAddress,
  lib,
  namespace,
  catalogue,
  pathsOfEntry,
  mountPathOf,
}:
let
  severityOf =
    entry: field: default:
    let
      v = entry.${field} or null;
    in
    if v == null || !(lib.isAttrs v) then default else (v.severity or default);

  becauseOf =
    entry: field:
    let
      v = entry.${field} or null;
    in
    if v == null || !(lib.isAttrs v) then null else (v.because or null);

  # A catalogue's own sentence, appended to the factory's. Never replacing it: the generic half
  # says which rule fired, which is what makes a message searchable across thirteen repositories.
  withBecause =
    entry: field: message:
    let
      b = becauseOf entry field;
    in
    message + lib.optionalString (b != null) (" " + b);

  # `idleSafe = false` and `idleSafe = { safe = false; severity = "warn"; because = "..."; }` are
  # the same fact stated at two volumes. The bare boolean refuses, because that is the answer that
  # protects work nobody is watching; a catalogue that has measured its own software and knows the
  # loss is tolerable says so explicitly.
  idleSafeOf =
    entry:
    let
      v = entry.idleSafe or true;
    in
    if lib.isAttrs v then (v.safe or true) else v;

  idleUnsafe = x: x.w.scaling == "scale-to-zero" && !(idleSafeOf x.entry);

  idleMessage =
    x:
    withBecause x.entry "idleSafe" (
      "${namespace}: workload `${x.name}` is declared scale-to-zero, and `${x.selected}` is "
      + "catalogued as unsafe to idle -- it has work that happens while nobody is looking. At "
      + "zero replicas that work does not happen late, it does not happen."
    );

  idleAssertions = map (x: {
    assertion = !(idleUnsafe x);
    message = idleMessage x;
  }) (lib.filter (x: severityOf x.entry "idleSafe" "refuse" == "refuse") workloads);

  idleWarnings = map (x: {
    when = idleUnsafe x;
    message = idleMessage x;
  }) (lib.filter (x: severityOf x.entry "idleSafe" "refuse" == "warn") workloads);

  # Both directions again. A dependency the catalogue names and the declaration leaves out is a
  # workload started without knowing where something is; one the declaration names and the
  # catalogue does not know about is a URL nothing will ever read.
  requiresAssertions = lib.concatMap (
    x:
    let
      inherit (x)
        name
        w
        entry
        selected
        ;
      catalogued = lib.attrNames (entry.requires or { });
      declared = lib.attrNames w.requires;
      missing = lib.subtractLists declared catalogued;
      stray = lib.subtractLists catalogued declared;
      shared = lib.filter (k: lib.elem k catalogued) declared;
      literals = lib.filter (k: isAddress (w.requires.${k}).endpoint) shared;
      wrongScheme = lib.filter (
        k:
        let
          want = (entry.requires.${k}).scheme or null;
        in
        want != null && !lib.hasPrefix "${want}://" (w.requires.${k}).endpoint
      ) shared;
    in
    [
      {
        assertion = missing == [ ];
        message =
          "${namespace}: workload `${name}` needs "
          + lib.concatMapStringsSep ", " (k: "`${k}`") missing
          + " and is not told where to find "
          + (if lib.length missing == 1 then "it" else "them")
          + ". A workload that starts without knowing where its dependency is fails later and "
          + "further from the cause than one that is refused here.";
      }
      {
        assertion = stray == [ ];
        message =
          "${namespace}: workload `${name}` is told where to find "
          + lib.concatMapStringsSep ", " (k: "`${k}`") stray
          + ", which `${selected}` does not read. An endpoint nothing consumes is a typo, "
          + "not a declaration.";
      }
      {
        # WHAT IS SPOKEN on the other end, when the catalogue knows. A queue reached over `http://`
        # and an index reached over `redis://` are both plausible strings and neither works, and
        # the failure arrives at the first request rather than at the render.
        assertion = wrongScheme == [ ];
        message =
          "${namespace}: workload `${name}` is given an endpoint for "
          + lib.concatMapStringsSep ", " (k: "`${k}`") wrongScheme
          + " that does not speak the protocol `${selected}` expects there. The catalogue "
          + "says which scheme belongs on each of these, because that is a property of the "
          + "software rather than of one cluster's routing.";
      }
      {
        assertion = literals == [ ];
        message =
          "${namespace}: workload `${name}` is given a literal ADDRESS for "
          + lib.concatMapStringsSep ", " (k: "`${k}`") literals
          + ". An address is one network on one day: name the service instead, or the workload "
          + "goes on holding a number nothing answers on and fails silently when it changes.";
      }
    ]
  ) workloads;

  # NESTED MOUNTS ARE ORDERED, AND THE ORDER IS THE CATALOGUE'S KEY NAMES.
  #
  # A workload that keeps one directory inside another -- an index at /data and the archive itself
  # at /data/archive -- gets both as separate mounts, and they are rendered in attribute order. If
  # the INNER name sorts first it is written first and the outer one is laid on top of it: the
  # archive is still on the disk and the application can no longer see it. Nothing fails, nothing
  # logs, and the workload comes up looking healthy against an empty directory.
  #
  # It is checked here rather than in each catalogue because it is a property of how mounts render,
  # which no catalogue can see, and the fix is always the same -- rename the keys so the outer one
  # sorts first.
  nestingAssertions = lib.concatMap (
    x:
    let
      inherit (x) name w entry;
      keys = sharedStateKeys entry w;
      pathOf = k: mountPathOf entry.state.${k};
      # EVERY path of a multi-mount volume, because a volume mounted at four places can cover
      # another one at any of them, and checking only the first is checking one case in four.
      nests =
        outer: inner:
        lib.any (o: lib.any (i: lib.hasPrefix "${o}/" i) (pathsOfEntry entry.state.${inner})) (
          pathsOfEntry entry.state.${outer}
        );
      pairs = lib.concatMap (
        outer:
        lib.concatMap (
          inner:
          lib.optional (
            outer != inner
            && backingKeyOf w outer != backingKeyOf w inner
            && nests outer inner
            && renderedVolumeNameOf x inner < renderedVolumeNameOf x outer
          ) { inherit outer inner; }
        ) keys
      ) keys;
    in
    map (c: {
      # ONLY when the CATALOGUE's own key names sort wrong. That is a bug in the catalogue and
      # nobody's cluster can be relying on it. A pair that sorts wrong only because a
      # DECLARATION renamed a volume is a different situation entirely -- the live object
      # already carries that name, so refusing would make it impossible to adopt a cluster's
      # own history, and the render would be refusing something already running. That case
      # warns; see below.
      assertion = !(c.inner < c.outer);
      message =
        "${namespace}: workload `${name}` mounts `${c.inner}` (${pathOf c.inner}) inside "
        + "`${c.outer}` (${pathOf c.outer}), and the CATALOGUE's names sort the wrong way "
        + "round. Mounts are rendered in attribute order, so `${c.inner}` would be written "
        + "first and `${c.outer}` laid on top of it -- the data is still on the disk and the "
        + "workload can no longer see it. Rename the keys so the outer one sorts first.";
    }) pairs
  ) commonStateWorkloads;

  # The same collision, caused by a rename rather than by the catalogue. It warns because a rename
  # records what a live object is ALREADY called: refusing would make an existing cluster
  # undeclarable, which is not the same service as catching a mistake.
  nestingWarnings = lib.concatMap (
    x:
    let
      inherit (x) name w entry;
      keys = sharedStateKeys entry w;
      pathOf = k: mountPathOf entry.state.${k};
      nests =
        outer: inner:
        lib.any (o: lib.any (i: lib.hasPrefix "${o}/" i) (pathsOfEntry entry.state.${inner})) (
          pathsOfEntry entry.state.${outer}
        );
      renamed = lib.concatMap (
        outer:
        lib.concatMap (
          inner:
          lib.optional (
            outer != inner
            && backingKeyOf w outer != backingKeyOf w inner
            && nests outer inner
            && !(inner < outer)
            && renderedVolumeNameOf x inner < renderedVolumeNameOf x outer
          ) { inherit outer inner; }
        ) keys
      ) keys;
    in
    map (c: {
      when = true;
      message =
        "${namespace}: workload `${name}` renames `${c.inner}` to "
        + "`${renderedVolumeNameOf x c.inner}`, which now sorts before `${renderedVolumeNameOf x c.outer}` -- "
        + "the volume covering it at ${pathOf c.outer}. Mounts render in that order, so the "
        + "outer one is laid over the inner and its data stops being visible. The names are "
        + "presumably what the live objects already carry, which is why this is not refused.";
    }) renamed
  ) commonStateWorkloads;

  # WHO IT RUNS AS, refused in both directions. An image that can only start as uid 0 and a
  # declaration that names a role are each individually sensible and together are a contradiction:
  # the role would be silently ignored, which is the worst outcome -- somebody believes they
  # dropped privileges. And an image that reads its ids from the environment with no role to read
  # gets no ids at all, so it runs as whatever the image's own USER is while the declaration looks
  # like it decided something.
in
{
  inherit
    severityOf
    withBecause
    idleAssertions
    idleWarnings
    requiresAssertions
    nestingAssertions
    nestingWarnings
    ;
}
