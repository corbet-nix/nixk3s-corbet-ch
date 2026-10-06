# SPDX-License-Identifier: MIT OR Apache-2.0
{
  pkgs,
  lib,
  nixidy,
  appsModule,
  addressingModule,
  consumerModule,
  mkConsumerModule,
  values,
}:
let
  base = import values { };

  mkEnv =
    v:
    nixidy.lib.mkEnv {
      inherit pkgs;
      modules = [
        appsModule
        addressingModule
        consumerModule
        v
      ];
    };

  mkEnvWithoutAddressing =
    v:
    nixidy.lib.mkEnv {
      inherit pkgs;
      modules = [
        appsModule
        consumerModule
        v
      ];
    };

  renders = v: (builtins.tryEval (builtins.seq (mkEnv v).environmentPackage.drvPath true)).success;

  failsWithUsing =
    mk: infix: v:
    let
      r = builtins.tryEval (
        lib.any (a: !a.assertion && lib.hasInfix infix a.message) (mk v).config.nixidy.assertions
      );
    in
    r.success && r.value;

  failsWith = failsWithUsing mkEnv;
  failsWithoutAddressingWith = failsWithUsing mkEnvWithoutAddressing;

  warnsWith =
    infix: v:
    let
      r = builtins.tryEval (
        lib.any (w: w.when && lib.hasInfix infix w.message) (mkEnv v).config.nixidy.warnings
      );
    in
    r.success && r.value;

  selectorCatalogue.only = {
    image = "registry.example.com/example-org/selector-fixture";
    ports = { };
    primaryPort = null;
    state = { };
  };

  mkSelectorConsumer =
    namespace: selector: extra:
    mkConsumerModule (
      {
        inherit namespace selector;
        catalogue = selectorCatalogue;
      }
      // extra
    );

  selectorValues = namespace: selector: {
    nixidy.target.repository = "https://example.com/example-org/example-gitops.git";
    nixidy.target.branch = "main";
    ${namespace} = {
      clusterPlatform = {
        namespace = "example-selector";
        project = "example";
      };
      applications.one = {
        ${selector} = "only";
      }
      // lib.optionalAttrs (selector != "version") {
        version = "1.0.0";
      };
    };
  };

  selectorFactoryEvaluates =
    module: values':
    (builtins.tryEval (
      builtins.seq
        (nixidy.lib.mkEnv {
          inherit pkgs;
          modules = [
            appsModule
            module
            values'
          ];
        }).config.nixk3s.apps.one.image
        true
    )).success;

  rejectsOptionPath =
    optionPath:
    let
      module = mkConsumerModule {
        namespace = "nixinvalidpath";
        inherit optionPath;
        catalogue = selectorCatalogue;
        selector = "service";
      };
      result = builtins.tryEval (
        builtins.deepSeq
          (module {
            config = { };
            inherit lib;
            options = { };
          }).options
          true
      );
    in
    !result.success;

  nestedConsumerModule = mkConsumerModule {
    namespace = "nixnested";
    optionPath = [
      "nixnested"
      "cluster"
    ];
    catalogue = selectorCatalogue;
    selector = "service";
  };

  nestedCfg =
    (nixidy.lib.mkEnv {
      inherit pkgs;
      modules = [
        appsModule
        nestedConsumerModule
        {
          options.nixnested.hostSurface = lib.mkOption { type = lib.types.str; };
          config.nixnested.hostSurface = "preserved sibling";
        }
        {
          nixidy.target.repository = "https://example.com/example-org/example-gitops.git";
          nixidy.target.branch = "main";
          nixnested.cluster = {
            clusterPlatform = {
              namespace = "example-nested";
              project = "example";
            };
            applications.one = {
              service = "only";
              version = "1.0.0";
            };
          };
        }
      ];
    }).config;

  flatPlatformConsumer = mkConsumerModule {
    namespace = "nixflatplatform";
    publishPlatformOptions = false;
    platformOf = { consumer, ... }: {
      inherit (consumer) namespace project origin;
    };
    originOptionPath = [
      "nixflatplatform"
      "origin"
    ];
    catalogue = selectorCatalogue;
    selector = "service";
    extraNamespaceOptions = {
      namespace = lib.mkOption { type = lib.types.str; };
      project = lib.mkOption { type = lib.types.str; };
      origin = lib.mkOption {
        type = lib.types.nullOr lib.types.str;
        default = null;
      };
    };
  };

  flatPlatformEnv = nixidy.lib.mkEnv {
    inherit pkgs;
    modules = [
      appsModule
      flatPlatformConsumer
      ({ options, ... }: {
        nixidy.assertions = [
          {
            assertion = !(options.nixflatplatform ? clusterPlatform);
            message = "fixture: a flat domain platform must not publish nested platform options";
          }
        ];
      })
      {
        nixidy.target.repository = "https://example.com/example-org/example-gitops.git";
        nixidy.target.branch = "main";
        nixflatplatform = {
          namespace = "example-flat-platform";
          project = "example-flat-project";
          applications.one = {
            service = "only";
            version = "1.0.0";
          };
        };
      }
    ];
  };

  flatPlatformCfg = flatPlatformEnv.config;

  # A consumer may force the generated app while collecting a wholly separate assertion. Missing
  # image inputs must still be reported by the factory's own guard rather than throwing while the
  # app is constructed and hiding both diagnostics behind a null interpolation.
  missingVersionConsumer = mkConsumerModule {
    namespace = "nixmissingversion";
    catalogue = selectorCatalogue;
    selector = "service";
  };

  missingVersionEnv = nixidy.lib.mkEnv {
    inherit pkgs;
    modules = [
      appsModule
      missingVersionConsumer
      ({ config, ... }: {
        nixidy.assertions = [
          {
            assertion = builtins.deepSeq config.nixk3s.apps.one false;
            message = "fixture: the generated app was forced by an unrelated assertion";
          }
        ];
      })
      {
        nixidy.target.repository = "https://example.com/example-org/example-gitops.git";
        nixidy.target.branch = "main";
        nixmissingversion = {
          clusterPlatform = {
            namespace = "example-missing-version";
            project = "example";
          };
          applications.one.service = "only";
        };
      }
    ];
  };

  missingVersionIsTotal =
    let
      result = builtins.tryEval (
        let
          assertions = missingVersionEnv.config.nixidy.assertions;
          expected = lib.any (
            a: !a.assertion && lib.hasInfix "says neither which version" a.message
          ) assertions;
          unrelated = lib.any (
            a: !a.assertion && lib.hasInfix "forced by an unrelated assertion" a.message
          ) assertions;
        in
        builtins.deepSeq [ expected unrelated ] (expected && unrelated)
      );
    in
    result.success && result.value;

  # Some established consumers use semantic camelCase state keys in their public declaration
  # contract even though a Kubernetes volume name must be a DNS label. The root resolver keeps
  # those two identities separate: declarations stay source-compatible while every rendered use
  # of the volume takes the catalogue's explicit Kubernetes name.
  volumeCatalogue.legacy = {
    image = "registry.example.com/example-org/legacy";
    ports = { };
    primaryPort = null;
    state = {
      legacyData = "/srv/legacy/data";
      cacheData = "/srv/legacy/cache";
    };
    volumeNames = {
      legacyData = "legacy-data";
      cacheData = "cache-data";
    };
    companions.reader = {
      image = null;
      ports = { };
      primaryPort = null;
      mounts.cacheData = [ { mountPath = "/srv/reader/cache"; } ];
    };
    init = [
      {
        name = "seed";
        image = null;
        command = [
          "sh"
          "-c"
        ];
        args = [ "test -d /srv/seed/data" ];
        mounts.legacyData = [ { mountPath = "/srv/seed/data"; } ];
      }
    ];
  };

  volumeCatalogue.shared = {
    image = "registry.example.com/example-org/shared-state";
    ports = { };
    primaryPort = null;
    state = {
      userfiles = "/srv/app/userfiles";
      plugins = "/srv/app/plugins";
      logs = "/srv/app/logs";
    };
    volumeNames.userfiles = "data";
    companions.reader = {
      image = null;
      ports = { };
      primaryPort = null;
      mounts.plugins = [ { mountPath = "/srv/reader/plugins"; } ];
    };
  };

  catalogueVolumeNameOf = { entry, ... }: key: entry.volumeNames.${key} or key;

  mkVolumeConsumer =
    resolver:
    mkConsumerModule {
      namespace = "nixvolume";
      roots.workloads = {
        catalogue = volumeCatalogue;
        selector = "service";
        volumeNameOf = resolver;
      };
    };

  volumeValues = {
    nixidy.target.repository = "https://example.com/example-org/example-gitops.git";
    nixidy.target.branch = "main";
    nixvolume = {
      clusterPlatform = {
        namespace = "example-volume";
        project = "example";
      };
      workloads.one = {
        service = "legacy";
        version = "1.0.0";
        state = {
          legacyData.hostPath = "/example/legacy/data";
          cacheData.hostPath = "/example/legacy/cache";
        };
      };
      workloads.two = {
        service = "shared";
        version = "1.0.0";
        state = {
          userfiles = {
            hostPath = "/example/shared";
            subPath = "userfiles";
            mountOrder = 0;
          };
          plugins = {
            sharedWith = "userfiles";
            subPath = "plugins";
            mountOrder = 1;
          };
          logs = {
            sharedWith = "userfiles";
            subPath = "logs";
            mountOrder = 2;
          };
        };
      };
    };
  };

  mkVolumeEnv =
    resolver: v:
    nixidy.lib.mkEnv {
      inherit pkgs;
      modules = [
        appsModule
        (mkVolumeConsumer resolver)
        v
      ];
    };

  volumeRenders =
    resolver:
    (builtins.tryEval (
      builtins.seq (mkVolumeEnv resolver volumeValues).environmentPackage.drvPath true
    )).success;

  volumeCfg = (mkVolumeEnv catalogueVolumeNameOf volumeValues).config;

  volumeWith =
    state:
    lib.recursiveUpdate volumeValues {
      nixvolume.workloads.two.state = state;
    };
  sharedState = volumeValues.nixvolume.workloads.two.state;

  with' = f: lib.recursiveUpdate base f;
  configOf = v: (mkEnv v).config;
  cfg = configOf base;
  names = xs: lib.sort (a: b: a < b) xs;
  vendorManifests = base.nixmulti.services.vendor.generatedManifests;

  addressed = with' {
    nixmulti.clusterPlatform.origin = "nixmulti";
    nixmulti.services.vendor.slot = 71;
    nixmulti.services.external.slot = 72;
    nixk3s.addressing = {
      enable = true;
      bands.consumer = {
        base = 64;
        description = "consumer factory fixture";
      };
      bindings.nixmulti = "consumer";
      fallbackBand = "consumer";
    };
  };
  addressedCfg = configOf addressed;

  missingAddressing = with' {
    # Leave only a direct holder. Grammar apps would themselves require the addressing module as
    # soon as origin is set, obscuring the reservation-specific factory assertion under test.
    nixmulti.services.web.enable = false;
    nixmulti.workers.agent.enable = false;
    nixmulti.clusterPlatform.origin = "nixmulti";
    nixmulti.services.vendor.slot = 71;
  };

  withoutWorkerVersion = base // {
    nixmulti = base.nixmulti // {
      workers = base.nixmulti.workers // {
        agent = builtins.removeAttrs base.nixmulti.workers.agent [ "version" ];
      };
    };
  };

  oneManifest = ''
    apiVersion: v1
    kind: ConfigMap
    metadata:
      name: deliberate-failure
  '';

in
{
  inherit
    with'
    base
    renders
    failsWithUsing
    failsWith
    failsWithoutAddressingWith
    warnsWith
    mkSelectorConsumer
    selectorValues
    selectorFactoryEvaluates
    rejectsOptionPath
    nestedCfg
    flatPlatformCfg
    missingVersionIsTotal
    catalogueVolumeNameOf
    volumeValues
    mkVolumeEnv
    volumeRenders
    volumeCfg
    volumeWith
    sharedState
    configOf
    cfg
    names
    vendorManifests
    addressed
    addressedCfg
    missingAddressing
    withoutWorkerVersion
    oneManifest
    ;
}
