# SPDX-License-Identifier: MIT OR Apache-2.0
{
  catalogue,
  surfacesOf,
  extendApp,
  stateAssertions,
  probeAssertions,
  envAssertions,
  identityAssertions,
  addressingAssertions,
  warnings,
  surfaceOptions,
  lib,
}:
let
  namespaceOptions = {
    origin = lib.mkOption {
      type = lib.types.str;
      default = "nixk3s";
      description = ''
        THE IDENTITY these surfaces are addressed under when the band model is part of the render.
        A repository naming itself is not a fleet fact — which band that name binds is, and it
        lives wherever the fleet is described. The default is this repository's own name because
        this repository is the one declaring them; a vendored copy declaring under another name
        says so here.
      '';
    };

    project = lib.mkOption {
      type = lib.types.str;
      default = "management";
      description = ''
        Delivery project these surfaces land in unless a declaration says otherwise. The tenancy
        model's first tier, which is where the things that MANAGE the cluster belong — the same
        distinction that decides what may be catalogued here at all.
      '';
    };

    emptyStartAccepted = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      readOnly = true;
      defaultText = lib.literalExpression "every `<surface>.<directory>` whose backing is allowed to create it when it is missing";
      description = ''
        The directories a declaration is allowed to start empty against, in the face of a catalogue
        entry saying they must already hold data. Read-only, and COUNTABLE on purpose, for the same
        reason the grammar counts its escape hatch: an exception nobody measures becomes the design.

        Every entry here is a live object that cannot take the safe backing without a rollout, so
        the list going down is a real migration and the list going up is a decision somebody made.
        A consumer can assert on it — most usefully that it is empty, or that it holds exactly the
        objects it held yesterday.
      '';
    };

    slots = lib.mkOption {
      type = lib.types.attrsOf lib.types.ints.unsigned;
      readOnly = true;
      defaultText = lib.literalExpression "every rendered surface that claims a slot";
      description = ''
        surface -> the position it claims. Nothing is rendered from it here: what an address looks
        like is the private layer's business, and this is what that layer reads to build one.
      '';
    };
  };

  surfaceDescription = ''
    The platform's own faces that run in this cluster, keyed by a name of your choosing.

    THE ENUM IS THE BOUNDARY. It is built from `lib/cockpit.nix`, so a workload this repository
    does not catalogue is not a refused value here — it is not a value. What may go into that
    catalogue is one test: a face belongs only if it would still be worth running on a cluster
    with no apps in it. Everything else is an app somebody HAS, and the grammar underneath is
    deliberately incurious about those.
  '';

  surfaceExample = lib.literalExpression ''
    {
      example-portal = {
        face = "homarr";
        version = "0.0.0";
        namespace = "example-cockpit";
        createNamespace = true;
        exposure = "nb";
        slot = 42;
        posixIdentity = { uid = 4242; gid = 4242; };
        state.appdata.hostPath = "/example/state/example-portal";
        secrets.example-portal-secrets.env.SECRET_ENCRYPTION_KEY = "encryption-key";
      };
    }
  '';

  enabledOptions = [
    "version"
    "createNamespace"
    "slot"
    "exposure"
    "scaling"
    "adopt"
    "state"
    "probes"
    "env"
  ];

  factoryModule = (import ../../lib/consumer.nix { inherit lib; }) {
    namespace = "nixk3s.cockpit";
    optionPath = [
      "nixk3s"
      "cockpit"
    ];
    publishPlatformOptions = false;
    platformOf = { consumer, ... }: {
      inherit (consumer) project origin;
    };
    originOptionPath = [
      "nixk3s"
      "cockpit"
      "origin"
    ];
    extraNamespaceOptions = namespaceOptions;

    roots.surfaces = {
      inherit catalogue enabledOptions;
      selector = "face";
      selectorDescription = surfaceOptions.face.description;
      extraOptions = builtins.removeAttrs surfaceOptions [ "face" ];
      extend = extendApp;
      description = surfaceDescription;
      example = surfaceExample;

      # State shape/backing, anchors, slot collisions, and object names are now shared. These are
      # the cockpit catalogue's own must-exist, probe, secret, identity, and composition rules.
      assertions =
        workloads:
        let
          surfaces = surfacesOf workloads;
        in
        stateAssertions surfaces
        ++ probeAssertions surfaces
        ++ envAssertions surfaces
        ++ identityAssertions surfaces
        ++ addressingAssertions surfaces;

      warnings = workloads: warnings (surfacesOf workloads);
    };

    extraConfig =
      workloads:
      let
        surfaces = surfacesOf workloads;
      in
      {
        nixk3s.cockpit.emptyStartAccepted = lib.mkOptionDefault (
          lib.concatMap (
            x:
            lib.mapAttrsToList (key: _: "${x.name}.${key}") (
              lib.filterAttrs (_: backing: backing.emptyStartAccepted != null) x.s.state
            )
          ) surfaces
        );
        nixk3s.cockpit.slots = lib.mkOptionDefault (
          lib.listToAttrs (
            map (x: lib.nameValuePair x.name x.s.slot) (lib.filter (x: x.s.slot != null) surfaces)
          )
        );
      };
  };
in
{
  inherit factoryModule;
}
