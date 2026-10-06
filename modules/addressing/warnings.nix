# SPDX-License-Identifier: MIT OR Apache-2.0
{
  cfg,
  apps,
  bandNames,
  lastSlotOf,
  showBand,
  claims,
  boundBandOf,
  addressable,
  showOrigin,
  showSlot,
  nextFreeIn,
  showRoom,
  lib,
}:
let
  capacityWarnings = map (
    band:
    let
      free = lib.length cfg.report.${band}.free;
    in
    {
      # `free < size` keeps an EMPTY narrow band quiet: a band nobody has
      # taken a slot in is not filling up, however few slots it holds.
      when =
        cfg.warnFreeAtOrBelow > 0
        && free > 0
        && free < cfg.bands.${band}.size
        && free <= cfg.warnFreeAtOrBelow;
      message =
        "band ${showBand band} has ${toString free} free slot(s) left of "
        + "${toString cfg.bands.${band}.size}. A band cannot be extended, so the next app past that "
        + "is an eval error, not a squeeze: "
        + (
          if cfg.report.${band}.origins == [ ] then
            "no origin binds it yet"
          else
            "origins " + lib.concatMapStringsSep ", " (o: "`${o}`") cfg.report.${band}.origins
        )
        + ".";
    }
  ) bandNames;

  ## ---------------------------------------------------------------------
  ## Grammar — checked whether or not the model is ENFORCED
  ##
  ## `enable` governs the POLICY: must every origin bind a band, must a slot sit
  ## inside the band its origin bound, is a full band an error. It does not
  ## govern the GRAMMAR. That a slot is a number and an origin a name is true of
  ## the DECLARATION, not of the guard, and a type that only holds while a flag
  ## is set is not a type — so these two assertions sit OUTSIDE the `mkIf` and
  ## everything below it does not.
  ##
  ## Without them, a repository that had not switched the band model on yet
  ## accepted `slot = "soon"` and rendered green, and found out on the day
  ## somebody enabled the model — which is the worst possible moment, because
  ## enabling it is when the numbers are all being read at once.
  ##
  ## Both exist for what they FORCE rather than for what they compare, and both
  ## read a display helper on purpose. A helper that appears only inside
  ## assertion MESSAGES is never evaluated — the module system formats the
  ## failing assertions and nothing else — so reading one from an assertion
  ## EXPRESSION is the only way its terms get checked at all. That is also why
  ## neither may be simplified away as a tautology. They are tautologies; being
  ## one is the job.
  ## ---------------------------------------------------------------------

  bandGrammar = lib.mapAttrsToList (band: _: {
    # `showBand` is the only reader of `bands.<name>.description` in this
    # file, and its four other call sites are all messages. Reading it here
    # forces the description, plus the `base` and `size` that `lastSlotOf`
    # needs — none of which anything else touches while the model is off.
    assertion = showBand band != "";
    message =
      "band `${band}` cannot describe itself. Its `base`, `size` and `description` are read here so "
      + "that they are read at all: an option nothing reads is an option whose type is never checked, "
      + "and a band declared with a description that is not a string would otherwise pass.";
  }) cfg.bands;

  appGrammar = name: app: [
    {
      assertion = showSlot app != "";
      message =
        "app `${name}` cannot state its slot. The number is read here so that it is read at all: with "
        + "the band model switched off nothing else in this module touches it, and an option nothing "
        + "reads is an option whose type is never checked.";
    }
    {
      assertion = showOrigin app != "";
      message =
        "app `${name}` cannot state its origin. Read here for the same reason as its slot: a name that "
        + "is only checked while a flag is set is not checked.";
    }
  ];

  appWarnings =
    name: app:
    let
      bound = boundBandOf app;
      next = nextFreeIn bound;
    in
    [
      {
        when = addressable app && app.slot == null && next != null;
        message =
          "app `${name}` renders a Service but claims no slot, so its in-cluster address is whatever "
          + "the cluster hands out and it has no identity in any other plane. Here "
          + showRoom bound
          + " — set `nixk3s.apps.${name}.slot` to it, or to another free slot in that band if this "
          + "app belongs elsewhere in the band's own order.";
      }
    ];
in
{
  inherit
    capacityWarnings
    bandGrammar
    appGrammar
    appWarnings
    ;
}
