# SPDX-License-Identifier: MIT OR Apache-2.0
# nixk3s.addressing — the band model: which slots a declaring repository's apps
# are allowed to occupy, and a guard that refuses everything outside them.
#
# THE MODEL, in three terms:
#
#   SLOT     One number, held by one addressable workload. It is NOT an address.
#            It is an identity that the layers underneath map INTO addresses,
#            and a fleet normally maps the same number into more than one space
#            at once — an in-cluster address in one range, an overlay peer
#            address in another, the DNS names derived from those. That
#            correspondence is the whole value of the model (one registry drives
#            every plane from a single number) and equally the whole hazard: a
#            slot that moves moves every one of those planes at the same
#            instant.
#
#   BAND     A contiguous run of slots (sixteen by default) reserved for one
#            category of thing.
#
#   BINDING  A declaring module set — in practice a repository — binds exactly
#            ONE band, and every app it declares takes its slot from that band.
#
# BINDING IS NOT OPTIONAL. A repository that binds a band is one you can deploy
# into the cluster while knowing where its services will land; a repository that
# binds none has to be reasoned about one app at a time, forever. So while this
# module is enabled, an app whose origin binds no band fails eval. Where the
# right category is genuinely not obvious, bind the fallback band
# (`fallbackBand`) DELIBERATELY — a decision somebody can find later. That is
# also why there is no implicit fallback: a silent default is exactly how
# everything ends up in the grab-bag band without anyone ever choosing it.
#
# ENABLING GOVERNS ENFORCEMENT, NOT GRAMMAR. What `enable` switches on is every
# guard in this file: bind a band, sit inside it, do not run out of room. What
# it does not switch off is the TYPE of a declaration — a slot is a number and
# an origin is a name whether or not anything is currently checking where the
# number lands. A module that validated nothing while disabled would let a
# repository accumulate ill-typed slots quietly and then meet all of them at
# once on the day it turned the model on, which is the worst moment to find out.
#
# WHAT IS PUBLIC HERE AND WHAT IS NOT. The mechanism is public; the layout is
# not. This module declares the terms — bands exist, they have a base and a
# size, origins bind them, apps take slots inside them — and knows no band, no
# base, no slot and no binding of its own. Every one of those is a value the
# consumer supplies, exactly as `nixk3s.apps` takes its namespaces and node
# paths. Which category owns which range, and which repository owns which
# category, is the shape of somebody's fleet and stays in the repository that
# owns the fleet.
#
# A GUARD, NOT AN ALLOCATOR — the load-bearing decision in this file. Nothing
# here assigns a slot and nothing here moves one. Existing slots are LIVE
# IDENTITIES: an allocator that tidied a band would rewrite an in-cluster
# address and an overlay peer address in one commit, and the app would come back
# somewhere other than where every consumer of it expects. So the module does
# exactly two things:
#
#   1. it REFUSES, at eval, a slot outside the band its origin bound, naming the
#      app, the slot, the band the slot landed in and the band it should be in;
#   2. it REPORTS the next free slot in a band (`report.<band>.nextFree`), so
#      the human adding an app is told the number instead of guessing it.
#
# The report fills BOTTOM-UP — `nextFree` is always the lowest free slot in the
# band — because that is the convention these bands are allocated by. It stays
# advice rather than an assignment for a second reason beyond safety: a band is
# ordered internally too (an operator conventionally sits just below the
# instances it operates), and only the person adding the app knows which of
# those two things they are adding.
#
# CAPACITY IS FINITE AND THE ERROR SAYS SO. A band holds `size` slots and
# nothing in this module can extend it. A band that fills up therefore fails
# eval with "this band is full" the moment another addressable app is bound to
# it — instead of leaving somebody to pick a plausible-looking number that
# belongs to a different category, which is a collision in every plane the slot
# feeds at once. `warnFreeAtOrBelow` says so earlier, while there is still room
# to plan.
{
  lib,
  config,
  options,
  ...
}:
let
  inherit
    (import ./bands.nix {
      inherit
        showRoom
        lib
        config
        options
        ;
    })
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
  inherit
    (import ./claims.nix {
      inherit
        cfg
        apps
        lastSlotOf
        slotsOf
        inBand
        claims
        lib
        ;
    })
    claimantsOf
    duplicatedSlots
    reportOf
    burnsGpu
    boundBandOf
    addressable
    ;
  inherit
    (import ./capacity.nix {
      inherit
        cfg
        bandContaining
        showBand
        boundBandOf
        lib
        ;
    })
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
  inherit
    (import ./assertions.nix {
      inherit
        cfg
        apps
        bandNames
        lastSlotOf
        inBand
        bandContaining
        showBand
        claims
        claimantsOf
        duplicatedSlots
        burnsGpu
        boundBandOf
        addressable
        showOrigin
        originName
        showSlot
        showBound
        showLanded
        nextFreeIn
        takenIn
        sizeOf
        showRoom
        lib
        ;
    })
    bandAssertions
    appAssertions
    ;
  inherit
    (import ./warnings.nix {
      inherit
        cfg
        apps
        bandNames
        lastSlotOf
        showBand
        claims
        boundBandOf
        addressable
        showOrigin
        showSlot
        nextFreeIn
        showRoom
        lib
        ;
    })
    capacityWarnings
    bandGrammar
    appGrammar
    appWarnings
    ;

in
import ./declarations.nix {
  inherit
    cfg
    apps
    enabledApps
    bandNames
    reservationAssertions
    reportOf
    bandAssertions
    appAssertions
    capacityWarnings
    bandGrammar
    appGrammar
    appWarnings
    config
    lib
    options
    ;
}
