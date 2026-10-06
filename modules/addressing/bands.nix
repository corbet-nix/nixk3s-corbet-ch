# SPDX-License-Identifier: MIT OR Apache-2.0
{
  showRoom,
  lib,
  config,
  options,
}:
let
  cfg = config.nixk3s.addressing;

  # The app grammar is a SIBLING, not a dependency: this module adds two terms
  # to `nixk3s.apps` and governs them, but the option is owned (and defaulted)
  # by the apps module. Reading `config.nixk3s.apps` when nothing has defined it
  # and no default exists would throw, so the definedness is checked first —
  # which is also correct when the apps module IS present and simply has no apps.
  apps = lib.optionalAttrs options.nixk3s.apps.isDefined config.nixk3s.apps;
  enabledApps = lib.filterAttrs (_: app: app.enable or true) apps;

  ## ---------------------------------------------------------------------
  ## Bands
  ## ---------------------------------------------------------------------

  bandNames = lib.attrNames cfg.bands;
  lastSlotOf = band: cfg.bands.${band}.base + cfg.bands.${band}.size - 1;
  slotsOf = band: lib.range cfg.bands.${band}.base (lastSlotOf band);
  inBand = band: slot: slot >= cfg.bands.${band}.base && slot <= lastSlotOf band;

  # Which band a NUMBER falls in, independent of who claimed it — the honest
  # answer to "where did this slot actually land", which is what an out-of-band
  # error has to be able to say. `null` when the number is outside every band.
  bandContaining = slot: lib.findFirst (band: inBand band slot) null bandNames;

  # A band in a message: its name, plus the description it was declared with.
  # A band name is short enough to be ambiguous a year later, and the eval
  # errors are the place that ambiguity actually costs someone time.
  showBand =
    band:
    "`${band}`"
    + lib.optionalString (
      cfg.bands ? ${band} && cfg.bands.${band}.description != ""
    ) " (${cfg.bands.${band}.description})"
    +
      lib.optionalString (cfg.bands ? ${band})
        " = slots ${toString cfg.bands.${band}.base}..${toString (lastSlotOf band)}";

  ## ---------------------------------------------------------------------
  ## Occupancy
  ##
  ## Occupancy is counted by POSITION, never by binding: two apps on one number
  ## collide in every address space that number feeds, whichever repository
  ## declared them, and an app whose slot is out of its own band still occupies
  ## the band it landed in until somebody moves it deliberately.
  ## ---------------------------------------------------------------------

  appClaims = lib.mapAttrsToList (name: app: {
    inherit name;
    inherit (app) slot;
  }) (lib.filterAttrs (_: app: app.slot != null) enabledApps);

  # Positions held by something this module does not render. They occupy the number space exactly
  # as an app does — the whole point is that occupancy is counted by POSITION, never by who declared
  # it or whether this grammar happens to render it. Folding them in here rather than at each use
  # means every guard that counts occupancy sees them without being told about them twice.
  reservationClaims = lib.mapAttrsToList (name: r: {
    inherit name;
    inherit (r) slot;
  }) cfg.reservations;

  claims = appClaims ++ reservationClaims;

  # A reservation is held to the SAME band rule as an app: a position drawn from a band its origin
  # does not bind is out of place whether or not this module renders the thing holding it. Stated
  # separately from the app guards because a reservation has no ports, no Service and no GPU
  # question — only an origin and a number — so reusing the app assertion would mean inventing
  # answers to questions a reservation cannot be asked.
  reservationAssertions = lib.mapAttrsToList (
    name: r:
    let
      bound = if cfg.bindings ? ${r.origin} then cfg.bindings.${r.origin} else null;
    in
    {
      assertion = bound != null && cfg.bands ? ${bound} && inBand bound r.slot;
      message =
        "reservation `${name}` holds slot ${toString r.slot} for origin `${r.origin}` (${r.note}), "
        + (
          if bound == null then
            "and that origin binds no band. A reservation exists to make a held position VISIBLE in "
            + "the occupancy report, which it cannot be without a band to be visible in. Bind the "
            + "origin, or drop the reservation and accept that the number reads as free."
          else if !(cfg.bands ? ${bound}) then
            "and its origin binds `${bound}`, which is not a band that exists."
          else
            "which is outside ${showRoom bound}, the band its origin binds. A slot is one identity "
            + "in every address space the fleet maps it into, so nothing here will move it for you. "
            + "Either the number is wrong or the origin is."
        );
    }
  ) cfg.reservations;

in
{
  inherit
    cfg
    apps
    enabledApps
    bandNames
    lastSlotOf
    slotsOf
    inBand
    bandContaining
    showBand
    claims
    reservationAssertions
    ;
}
