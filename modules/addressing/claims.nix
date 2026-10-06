# SPDX-License-Identifier: MIT OR Apache-2.0
{
  cfg,
  apps,
  lastSlotOf,
  slotsOf,
  inBand,
  claims,
  lib,
}:
let
  claimantsOf = slot: map (c: c.name) (lib.filter (c: c.slot == slot) claims);

  duplicatedSlots = lib.filter (slot: lib.length (claimantsOf slot) > 1) (
    lib.unique (map (c: c.slot) claims)
  );

  reportOf =
    band:
    let
      taken = lib.filter (c: inBand band c.slot) claims;
      takenSlots = lib.unique (map (c: c.slot) taken);
      free = lib.filter (slot: !(lib.elem slot takenSlots)) (slotsOf band);
    in
    {
      inherit (cfg.bands.${band}) base size;
      last = lastSlotOf band;
      taken = lib.listToAttrs (map (c: lib.nameValuePair (toString c.slot) c.name) taken);
      inherit free;
      # Lowest first: the bands are filled bottom-up, so the lowest free slot is
      # the one the convention asks for.
      nextFree = if free == [ ] then null else lib.head free;
      origins = lib.attrNames (lib.filterAttrs (_: b: b == band) cfg.bindings);
    };

  ## ---------------------------------------------------------------------
  ## Per-app resolution
  ## ---------------------------------------------------------------------

  # Does this app BURN the card? `gpu` is the apps module's own term for it and
  # already carries exactly that meaning — the container requests a device — so
  # nothing new has to be declared, and there is no second place to keep in
  # step. `or false` for the same reason `addressable` has `or { }`: this module
  # composes with an apps module that may not be present at all.
  burnsGpu = app: (app.gpu or false);

  # The band an app's ORIGIN bound, or null when the app names no origin, the
  # origin binds nothing, or the binding names a band nobody declared. Each of
  # those has its own assertion below, so this only has to stay total.
  #
  # THE GPU OVERRIDE comes first, and it is the one rule that lets a repository
  # address into two bands. Direct GPU burn pulls an app to `gpuBand` whatever
  # its origin bound, because the card is a single physical resource the whole
  # fleet contends for: what an app is ABOUT is its repository's business, but
  # what it CONTENDS FOR has to be legible from the address alone. The test is
  # burning the card, NOT being AI-adjacent — an app that reaches a model over
  # somebody else's endpoint never fires this, which is why it keys off `gpu`
  # (a device request) rather than off a subject.
  #
  # Two bands per repository are safe ONLY with a rule deciding which, and this
  # is that rule: mechanical, derived from a term the app already declares for
  # other reasons, and impossible to apply by accident. Without `gpuBand` set,
  # nothing here fires and the binding is the sole answer, exactly as before.
  boundBandOf =
    app:
    if cfg.gpuBand != null && burnsGpu app && cfg.bands ? ${cfg.gpuBand} then
      cfg.gpuBand
    else if app.origin == null then
      null
    else if !(cfg.bindings ? ${app.origin}) then
      null
    else if !(cfg.bands ? ${cfg.bindings.${app.origin}}) then
      null
    else
      cfg.bindings.${app.origin};

  # An app that renders a Service is an app with an in-cluster address, which is
  # what a slot names. A portless workload (a worker, a cron-shaped process) has
  # nothing to address and is not asked for one.
  #
  # READ THE APP'S OWN AUTHORITY, do not re-derive it. "Has ports" and "has an
  # address" came apart in BOTH directions once a pod could hold several
  # containers: an app whose only listening socket is on a companion has an
  # empty `ports` and DOES render a Service, and an app that unpublishes its one
  # port has ports and renders NONE. Either mistake is a silent slot-guard
  # failure, and two derivations of one fact in two modules is a fact that
  # drifts.
  #
  # Both `or`s keep this total when the apps module is absent and neither term
  # exists at all.
  addressable = app: app.rendersService or ((app.ports or { }) != { });

  # Never interpolate a nullable straight into a message. The module system
  # keeps only the FAILING assertions and formats those messages, so a message
  # is evaluated at exactly the moment its own assertion has failed — and one
  # that coerces a `null` there takes the whole evaluation down instead of
  # reporting anything. The same filtering is why a value mentioned only in a
  # message is never forced, and therefore never type-checked: whatever an
  # assertion wants checked has to appear in its `assertion` expression, or in
  # something the render reads.
  #
  # "OR IN SOMETHING THE RENDER READS" is the half that is easy to get wrong,
  # and it is worth stating here because this comment is the one the rest of the
  # family copies. A read behind an `mkIf`, an `if/else` branch or the far side
  # of a short-circuit is not a read for the declarations that take the other
  # path — the value is discarded unevaluated and its type goes unchecked for
  # exactly those. Searching for values that appear only in messages does not
  # find that; the question that finds both is "is this forced on EVERY path?".
  # See `studies/what-forces-this-option.md`.
in
{
  inherit
    claimantsOf
    duplicatedSlots
    reportOf
    burnsGpu
    boundBandOf
    addressable
    ;
}
