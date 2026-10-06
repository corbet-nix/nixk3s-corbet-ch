# SPDX-License-Identifier: MIT OR Apache-2.0
# nixk3s.cockpit — the platform's own faces: declare which of them run in the cluster, and render
# them through the app grammar.
#
# ── WHY A CATALOGUE HERE DOES NOT BREAK THIS REPOSITORY'S CHARTER ──────────────────────────────
#
# Everything else here is MECHANISM. The app grammar renders whatever anybody declares and
# deliberately knows nothing about what kind of apps they have: a taxonomy of applications belongs
# to whoever ships the applications, and a repository that grows one has started choosing which
# software its users are allowed to run.
#
# NOTHING IN THIS MODULE IS AN APP YOU HAVE. A cockpit face is the platform looking at itself — the
# thing you open to find out whether the cluster that runs your apps is working. Delete every
# workload on the cluster and this catalogue is unchanged and still has a job: there is still a
# cluster, and it still has to be watchable. A catalogue of "apps you have" is empty on that same
# cluster, which is exactly the difference and exactly the test:
#
#   A face belongs here only if it would still be worth running on a cluster with no apps in it.
#
# The GitOps controller, the console you look at objects through, and the portal that is the front
# door to those surfaces pass it. A wiki, a media server, a dashboard somebody likes do not,
# however often anyone opens them: they are things the platform CARRIES, and carrying is the
# grammar's business, which stays incurious about the cargo.
#
# ── STRUCTURALLY SEPARATE, NOT SEPARATE BY CONVENTION ──────────────────────────────────────────
#
# The dependency runs ONE WAY and the code says so. The grammar does not import this module and
# cannot see it; this module imports the grammar, because a translator with nothing to translate
# into is not a module. `nixidyModules.default` carries the grammar and its interlocks and NOT the
# cockpit, so a consumer who imports everything still acquires no opinion about which dashboards
# exist — taking the cockpit is its own deliberate line. That claim is checked rather than
# asserted: `checks.tenancy-renders` composes the grammar without this module, and would fail the
# day the grammar started needing it.
#
# ── A TRANSLATOR, NOT A RENDERER ───────────────────────────────────────────────────────────────
#
# This module DEFINES INTO `nixk3s.apps` and renders no Kubernetes object of its own. Everything
# expressible in the grammar's terms is expressed in them — the image, the ports, the exposure
# class, whether it may sleep, which directories it writes and what backs them. What this adds is
# the one thing the grammar cannot know: what a particular face IS. Which of them keeps a database
# and therefore cannot roll; which must never be started against an empty directory; which probes
# it needs, what answers them, and which probe it must never be given because the one time it
# answers late is the migration that must not be interrupted.
#
# ── THE KNOWLEDGE/VALUE SPLIT, ENFORCED RATHER THAN TRUSTED ────────────────────────────────────
#
# `lib/cockpit.nix` holds what is true of the software anywhere. A declaration holds what is true
# of one cluster. Neither may supply the other's half: the catalogue says WHERE inside the
# container a directory lives and only a declaration can say WHAT BACKS IT, the catalogue says
# WHICH probes exist and what page answers them and only a declaration can say HOW LONG each may
# take, the catalogue names the variables that must come from a Secret and only a declaration can
# name the Secret, and a declaration cannot reach the variables that describe the container's own
# insides at all.
#
# ONE REFUSAL IS WAIVABLE, AND ONLY IN ONE DIRECTION. A face the catalogue says must never start
# against an empty directory may be backed by one that creates it — but only by a declaration that
# is ADOPTING an existing object, that says in a sentence why the safe backing cannot be written
# yet, and only where the refusal would otherwise have fired. It then warns at every render and
# appears in `nixk3s.cockpit.emptyStartAccepted`, because the alternative is not a safer cluster:
# it is the same live object declared outside this module, where nothing counts it at all.
{
  config,
  lib,
  options,
  ...
}:

let
  inherit (import ./projection.nix { inherit lib config options; })
    cfg
    catalogue
    surfacesOf
    addressingComposed
    reservedEnvOf
    secretEnvNamesOf
    extendApp
    ;
  inherit
    (import ./assertions.nix {
      inherit
        catalogue
        addressingComposed
        reservedEnvOf
        secretEnvNamesOf
        lib
        options
        ;
    })
    stateAssertions
    probeAssertions
    envAssertions
    identityAssertions
    addressingAssertions
    ;
  inherit (import ./warnings.nix { inherit lib; }) warnings;
  inherit
    (import ./surface-options.nix {
      inherit
        cfg
        catalogue
        lib
        config
        options
        ;
    })
    surfaceOptions
    ;
  inherit
    (import ./factory.nix {
      inherit
        catalogue
        surfacesOf
        extendApp
        stateAssertions
        probeAssertions
        envAssertions
        identityAssertions
        addressingAssertions
        warnings
        surfaceOptions
        lib
        ;
    })
    factoryModule
    ;

in
{
  # The grammar, imported by the module that translates INTO it. The direction is the whole design:
  # this needs the grammar and the grammar must never need this.
  imports = [
    ../apps
    factoryModule
  ];
}
