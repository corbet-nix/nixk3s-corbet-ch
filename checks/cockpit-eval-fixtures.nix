# SPDX-License-Identifier: MIT OR Apache-2.0
{
  pkgs,
  lib,
  nixidy,
  cockpitModule,
  addressingModule,
  values,
}:
let
  base = import values;

  mkEnv =
    v:
    nixidy.lib.mkEnv {
      inherit pkgs;
      modules = [
        cockpitModule
        addressingModule
        v
      ];
    };

  # The cockpit ALONE: no grammar named here, because the module carries it.
  mkEnvNoBandModel =
    v:
    nixidy.lib.mkEnv {
      inherit pkgs;
      modules = [
        cockpitModule
        v
      ];
    };

  # `tryEval` alone forces only WHNF. Forcing the derivation path is what actually runs the module
  # system's type checks and the assertions underneath.
  rendersIn =
    env: v: (builtins.tryEval (builtins.seq (env v).environmentPackage.drvPath true)).success;
  renders = rendersIn mkEnv;

  # An assertion fired, AND it is the one meant: a refusal that happens for an unrelated reason is
  # a false pass, which is exactly the failure this repository's checks exist to make impossible.
  failsWithIn =
    env: infix: v:
    let
      r = builtins.tryEval (
        lib.any (a: !a.assertion && lib.hasInfix infix a.message) (env v).config.nixidy.assertions
      );
    in
    r.success && r.value;
  failsWith = failsWithIn mkEnv;

  warnsWith =
    infix: v: lib.any (w: w.when && lib.hasInfix infix w.message) (mkEnv v).config.nixidy.warnings;

  failureCountWith =
    infix: v:
    let
      result = builtins.tryEval (
        lib.length (
          lib.filter (a: !a.assertion && lib.hasInfix infix a.message) (mkEnv v).config.nixidy.assertions
        )
      );
    in
    if result.success then result.value else -1;

  warningCountWith =
    infix: v:
    lib.length (
      lib.filter (w: w.when && lib.hasInfix infix w.message) (mkEnv v).config.nixidy.warnings
    );

  # A surface with nothing declared at all, to prove the module is inert until something asks.
  emptyCfg =
    (mkEnv {
      nixidy.target.repository = "https://example.com/example-org/example-gitops.git";
      nixidy.target.branch = "main";
    }).config;

  goodCfg = (mkEnv base).config;

  acceptedCfg = (mkEnv (acceptedEmptyStart "the live volume already carries this backing")).config;

  with' = f: lib.recursiveUpdate base f;

  # The parked declaration, woken up. Every case that needs a SECOND rendered surface starts here,
  # because a second surface that is invalid for its own reasons would refuse for the wrong one.
  secondSurface =
    extra:
    with' {
      nixk3s.cockpit.surfaces.example-parked-portal = {
        enable = true;
        posixIdentity = {
          uid = 4343;
          gid = 4343;
        };
        state.appdata.hostPath = "/example/state/example-parked-portal";
        secrets.example-parked-secrets.env.SECRET_ENCRYPTION_KEY = "encryption-key";
        probes = probeBudget;
      }
      // extra;
    };

  # The budget every otherwise-valid surface below carries, so that a case about something else
  # cannot pass by failing the probe guard instead.
  probeBudget = {
    startup = {
      periodSeconds = 3;
      failureThreshold = 40;
      timeoutSeconds = 5;
    };
    readiness = {
      periodSeconds = 5;
      failureThreshold = 30;
      timeoutSeconds = 5;
    };
  };

  # The minimum a surface has to say, without the band model in the render at all.
  aloneWith = extra: {
    nixidy.target.repository = "https://example.com/example-org/example-gitops.git";
    nixidy.target.branch = "main";
    nixk3s.cockpit.surfaces.example-portal = {
      face = "homarr";
      version = "0.0.0";
      namespace = "example-cockpit";
      posixIdentity = {
        uid = 4242;
        gid = 4242;
      };
      state.appdata.hostPath = "/example/state/example-portal";
      secrets.example-portal-secrets.env.SECRET_ENCRYPTION_KEY = "encryption-key";
      probes = probeBudget;
    }
    // extra;
  };

  # The one shape that is legal WITH the creating backing: a surface adopting an object that
  # already carries it, saying in a sentence why it cannot be moved yet. Every case about the
  # waiver starts from this, so a refusal cannot pass for the wrong reason.
  acceptedEmptyStart =
    reason:
    with' {
      nixk3s.cockpit.surfaces.example-portal.state.appdata = {
        hostPathType = "DirectoryOrCreate";
        emptyStartAccepted = reason;
      };
    };

  overriddenPlatform = with' {
    nixk3s.cockpit = {
      origin = "example-cockpit-origin";
      project = "example-cockpit-project";
    };
  };
  overriddenPlatformCfg = (mkEnv overriddenPlatform).config;

  unslotted = secondSurface {
    namespace = "example-unslotted-cockpit";
    slot = null;
  };
  unslottedCfg = (mkEnv unslotted).config;

  parkedWithSlot = with' {
    nixk3s.cockpit.surfaces.example-parked-portal.slot = 99;
  };
  parkedWithSlotCfg = (mkEnv parkedWithSlot).config;

  claimBacked = with' {
    nixk3s.cockpit.surfaces.example-portal.state.appdata = {
      hostPath = lib.mkForce null;
      claim = "example-portal-data";
    };
  };
  claimBackedCfg = (mkEnv claimBacked).config;

  factoryOnlyTerms = [
    {
      path = [ "manifests" ];
      value = [ ];
    }
    {
      path = [ "companionImages" ];
      value.helper = "example.invalid/helper:1";
    }
    {
      path = [ "companionResources" ];
      value.helper.cpuRequest = "1m";
    }
    {
      path = [ "initImages" ];
      value.helper = "example.invalid/helper:1";
    }
    {
      path = [ "objectName" ];
      value = "example-portal";
    }
    {
      path = [ "replicas" ];
      value = 1;
    }
    {
      path = [ "harden" ];
      value = true;
    }
    {
      path = [ "resources" ];
      value.cpuRequest = "1m";
    }
    {
      path = [ "credentials" ];
      value.secret = "example-secret";
    }
    {
      path = [ "requires" ];
      value.example.endpoint = "https://example.invalid";
    }
    {
      path = [ "publicUrl" ];
      value = "https://example.invalid";
    }
    {
      path = [ "identity" ];
      value = "example";
    }
    {
      path = [ "args" ];
      value = [ ];
    }
  ];

  widenedStateTerms = [
    {
      path = [ "configMap" ];
      value = "example-config";
    }
    {
      path = [ "secret" ];
      value = "example-secret";
    }
    {
      path = [ "emptyDir" ];
      value = true;
    }
    {
      path = [ "ownership" ];
      value = "site-curated";
    }
    {
      path = [ "volumeName" ];
      value = "appdata";
    }
    {
      path = [ "readOnly" ];
      value = false;
    }
  ];

  surfaceTermConfig =
    term:
    lib.setAttrByPath (
      [
        "nixk3s"
        "cockpit"
        "surfaces"
        "example-portal"
      ]
      ++ term.path
    ) term.value;

  stateTermConfig =
    term:
    lib.setAttrByPath (
      [
        "nixk3s"
        "cockpit"
        "surfaces"
        "example-portal"
        "state"
        "appdata"
      ]
      ++ term.path
    ) term.value;

in
{
  inherit
    with'
    base
    mkEnv
    mkEnvNoBandModel
    rendersIn
    renders
    failsWithIn
    failsWith
    warnsWith
    failureCountWith
    warningCountWith
    emptyCfg
    goodCfg
    acceptedCfg
    secondSurface
    aloneWith
    acceptedEmptyStart
    overriddenPlatformCfg
    unslotted
    unslottedCfg
    parkedWithSlotCfg
    claimBacked
    claimBackedCfg
    factoryOnlyTerms
    widenedStateTerms
    surfaceTermConfig
    stateTermConfig
    ;
}
