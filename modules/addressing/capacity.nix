# SPDX-License-Identifier: MIT OR Apache-2.0
{
  cfg,
  bandContaining,
  showBand,
  boundBandOf,
  lib,
}:
let
  showOrigin = app: if app.origin == null then "(unset)" else "`${app.origin}`";
  originName = app: if app.origin == null then "<origin>" else app.origin;
  showSlot = app: if app.slot == null then "(none)" else toString app.slot;
  showBound =
    app:
    let
      band = boundBandOf app;
    in
    if band == null then "(no band)" else showBand band;
  showLanded =
    app:
    if app.slot == null then
      "(no slot)"
    else
      let
        band = bandContaining app.slot;
      in
      if band == null then "no declared band at all" else showBand band;

  nextFreeIn =
    band: if band == null || !(cfg.report ? ${band}) then null else cfg.report.${band}.nextFree;

  takenIn =
    band:
    if band == null || !(cfg.report ? ${band}) then [ ] else lib.attrValues cfg.report.${band}.taken;

  sizeOf = band: if band == null || !(cfg.bands ? ${band}) then 0 else cfg.bands.${band}.size;

  # What to tell someone whose app has to end up somewhere in `band`: the number
  # to use, or the fact that there is no number left to give them.
  showRoom =
    band:
    let
      next = nextFreeIn band;
    in
    if band == null || !(cfg.bands ? ${band}) then
      "there is no band to place it in"
    else if next == null then
      "band `${band}` is full: all ${toString (sizeOf band)} of its slots are taken"
    else
      "the next free slot in band `${band}` is ${toString next}";

  ## ---------------------------------------------------------------------
  ## Assertions
  ## ---------------------------------------------------------------------

in
{
  inherit
    showOrigin
    originName
    showSlot
    showBound
    showLanded
    nextFreeIn
    takenIn
    sizeOf
    showRoom
    ;
}
