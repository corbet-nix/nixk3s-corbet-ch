# SPDX-License-Identifier: MIT OR Apache-2.0
{
  cfg,
  apps,
  bandNames,
  lastSlotOf,
  inBand,
  bandContaining,
  showBand,
  claims,
  claimantsOf,
  duplicatedSlots,
  burnsGpu,
  boundBandOf,
  addressable,
  showOrigin,
  originName,
  showSlot,
  showBound,
  showLanded,
  nextFreeIn,
  takenIn,
  sizeOf,
  showRoom,
  lib,
}:
let
  bandAssertions =
    lib.mapAttrsToList (origin: band: {
      assertion = cfg.bands ? ${band};
      message =
        "origin `${origin}` binds band `${band}`, which `nixk3s.addressing.bands` does not declare. "
        + "A binding to a band that does not exist governs nothing: every slot in that origin would "
        + "pass unchecked. Declare the band, or bind one of "
        + (
          if bandNames == [ ] then
            "the bands you declare"
          else
            lib.concatMapStringsSep ", " (b: "`${b}`") bandNames
        )
        + ".";
    }) cfg.bindings
    ++ [
      {
        assertion = cfg.fallbackBand == null || cfg.bands ? ${cfg.fallbackBand};
        message =
          "`nixk3s.addressing.fallbackBand` names band "
          + "`${toString cfg.fallbackBand}`, which is not declared in `nixk3s.addressing.bands`. "
          + "The fallback is what an origin binds when the right category is not obvious; a fallback "
          + "that does not exist turns that into an eval error at the worst possible moment.";
      }
      {
        # Fail LOUD rather than silently stop overriding. An undeclared `gpuBand`
        # makes `boundBandOf` fall through to the origin's binding, so every GPU
        # app would quietly go back to being judged against its repository's band
        # — the guard would still pass, and the one rule that keeps the card's
        # tenants legible would have been switched off by a typo.
        assertion = cfg.gpuBand == null || cfg.bands ? ${cfg.gpuBand};
        message =
          "`nixk3s.addressing.gpuBand` names band `${toString cfg.gpuBand}`, which is not declared in "
          + "`nixk3s.addressing.bands`. That would not disable the override loudly — it would disable "
          + "it SILENTLY, sending every GPU app back to its origin's band with the guard still green. "
          + "Declare the band, or unset `gpuBand` deliberately.";
      }
    ]
    ++ map (pair: {
      assertion = false;
      message =
        "bands ${showBand pair.a} and ${showBand pair.b} overlap. One slot would then belong to two "
        + "categories at once, and which one a guard reports would depend on attribute order — so "
        + "the overlap is refused instead. Bands are contiguous, non-overlapping runs.";
    }) overlappingBands
    ++ map (slot: {
      assertion = false;
      message =
        "slot ${toString slot} is claimed by more than one app: "
        + lib.concatMapStringsSep ", " (n: "`${n}`") (claimantsOf slot)
        + ". A slot is ONE identity in every address space the fleet maps it into, so two claimants "
        + "is a collision in all of them at once. Give one of them another slot — "
        + showRoom (bandContaining slot)
        + ".";
    }) duplicatedSlots;

  overlappingBands =
    let
      names = bandNames;
      count = lib.length names;
      overlaps = a: b: cfg.bands.${a}.base <= lastSlotOf b && cfg.bands.${b}.base <= lastSlotOf a;
    in
    lib.concatMap (
      i:
      lib.concatMap (
        j:
        let
          a = lib.elemAt names i;
          b = lib.elemAt names j;
        in
        lib.optional (overlaps a b) { inherit a b; }
      ) (lib.range (i + 1) (count - 1))
    ) (lib.range 0 (count - 1));

  appAssertions =
    name: app:
    let
      bound = boundBandOf app;
    in
    [
      {
        assertion = app.origin != null;
        message =
          "app `${name}` names no `origin`, so nothing says which repository declared it and nothing "
          + "says which band its slot may come from. Every declaring module set binds a band — set "
          + "`nixk3s.apps.${name}.origin` to the name of the one that declares this app.";
      }
      {
        assertion = app.origin == null || cfg.bindings ? ${app.origin};
        message =
          "app `${name}` comes from origin ${showOrigin app}, which binds no band. Every origin must "
          + "bind one: that is what makes a repository deployable into this cluster without reasoning "
          + "about its apps one at a time. Set `nixk3s.addressing.bindings.${originName app}`"
          +
            lib.optionalString (cfg.fallbackBand != null)
              ", and when the right category is genuinely not obvious bind the fallback band `${toString cfg.fallbackBand}` deliberately rather than leaving this unset"
          + ".";
      }
      {
        # THE GUARD. Not a warning, and not a fixup: the slot is already an
        # identity in several address spaces, so the only safe thing to do with
        # a wrong one is refuse it and let a human move it knowingly.
        assertion = app.slot == null || bound == null || inBand bound app.slot;
        message =
          "app `${name}` claims slot ${showSlot app}, which is in ${showLanded app}, but "
          + (
            # Say WHY the band is the band. For a GPU app the origin's binding is
            # not the answer, and reporting it as though it were sends the reader
            # to rebind a repository that was never wrong.
            if cfg.gpuBand != null && burnsGpu app && cfg.bands ? ${cfg.gpuBand} then
              "it BURNS THE GPU (`gpu = true`), which takes ${showBound app} regardless of what its "
              + "origin ${showOrigin app} bound. A slot is one identity in every address space the "
              + "fleet maps it into, so nothing here will move it for you — moving it changes all of "
              + "them at once. Give the app a slot inside the GPU band (${showRoom bound}); do NOT "
              + "rebind its origin, which governs where its NON-GPU apps land."
            else
              "its origin ${showOrigin app} binds ${showBound app}. A slot is one identity in every "
              + "address space the fleet maps it into, so nothing here will move it for you — moving "
              + "it changes all of them at once. Either give the app a slot inside its own band "
              + "(${showRoom bound}), or rebind its origin."
          );
      }
      {
        # Capacity, said clearly and at eval, rather than left to become a
        # collision or a number borrowed from the neighbouring category.
        assertion = !(addressable app) || app.slot != null || bound == null || nextFreeIn bound != null;
        message =
          "app `${name}` renders a Service and so needs a slot, but its origin ${showOrigin app} binds "
          + "${showBound app}, which is FULL — all ${toString (sizeOf bound)} slots are taken by "
          + lib.concatMapStringsSep ", " (n: "`${n}`") (takenIn bound)
          + ". A band cannot be extended. Bind this origin to a band with room, or free a slot "
          + "deliberately — reassigning one that is in use changes a live address in every plane that "
          + "slot feeds.";
      }
    ];

  ## ---------------------------------------------------------------------
  ## Warnings
  ## ---------------------------------------------------------------------

in
{
  inherit bandAssertions appAssertions;
}
