# SPDX-License-Identifier: MIT OR Apache-2.0
{
  lib,
  config,
  pkgs,
  ...
}:

let
  cfg = config.nixk3s.flux;

  upstreamArg = lib.escapeShellArg (toString cfg.upstreamManifest);

  controllers = pkgs.runCommand "flux-${cfg.version}.yaml" { } ''
    ${lib.getExe cfg.fluxcutPackage} \
      ${upstreamArg} \
      "$out" \
      ${lib.escapeShellArg cfg.sourceImage} \
      ${lib.escapeShellArg cfg.kustomizeImage} \
      ${lib.escapeShellArg cfg.watcherImage} \
      ${lib.escapeShellArgs cfg.shards}
  '';
in
{
  options.nixk3s.flux = {
    enable = lib.mkEnableOption "Flux controllers rendered as a k3s auto-deploy manifest via fluxcut";

    fluxcutPackage = lib.mkOption {
      type = lib.types.package;
      description = ''
        Prebuilt package providing the `fluxcut` executable (exposed via
        `meta.mainProgram` or `bin/fluxcut`). Required when
        `nixk3s.flux.enable` is `true`.
      '';
    };

    version = lib.mkOption {
      type = lib.types.str;
      description = ''
        Flux release version string used in the rendered derivation name
        `flux-<version>.yaml` (for example `"2.9.6"`). Must not be empty
        when enabled.
      '';
    };

    upstreamManifest = lib.mkOption {
      type = lib.types.either lib.types.package lib.types.path;
      description = ''
        Caller-supplied upstream Flux `install.yaml`, as a file path or a
        package derivation providing it. Passed unchanged as the first
        argument to `fluxcut`.
      '';
    };

    sourceImage = lib.mkOption {
      type = lib.types.str;
      description = ''
        Pinned `source-controller` image reference passed to `fluxcut`.
        Must not be empty when enabled.
      '';
    };

    kustomizeImage = lib.mkOption {
      type = lib.types.str;
      description = ''
        Pinned `kustomize-controller` image reference passed to `fluxcut`.
        Must not be empty when enabled.
      '';
    };

    watcherImage = lib.mkOption {
      type = lib.types.str;
      description = ''
        Pinned `source-watcher` image reference passed to `fluxcut`.
        Must not be empty when enabled.
      '';
    };

    shards = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [ ];
      description = ''
        Extra `kustomize-controller` shards rendered by `fluxcut`, each as
        `"<shard>"` or `"<shard>:<manager>,..."`. Entries must not be empty.
      '';
    };

    manifestName = lib.mkOption {
      type = lib.types.str;
      default = "flux";
      description = ''
        Key under `services.k3s.manifests` for the rendered Flux manifest.
        Must not be empty when enabled.
      '';
    };

    manifest = lib.mkOption {
      type = lib.types.package;
      readOnly = true;
      internal = false;
      defaultText = lib.literalExpression "rendered flux-<version>.yaml derivation";
      description = ''
        The rendered `flux-<version>.yaml` derivation produced by running
        `fluxcut` on the caller-supplied upstream manifest. Exposed for
        inspection; the same derivation is registered under
        `services.k3s.manifests.<manifestName>.source`.
      '';
    };
  };

  config = lib.mkIf cfg.enable {
    assertions = [
      {
        assertion = cfg.version != "";
        message = "nixk3s.flux.version must not be empty.";
      }
      {
        assertion = cfg.sourceImage != "";
        message = "nixk3s.flux.sourceImage must not be empty.";
      }
      {
        assertion = cfg.kustomizeImage != "";
        message = "nixk3s.flux.kustomizeImage must not be empty.";
      }
      {
        assertion = cfg.watcherImage != "";
        message = "nixk3s.flux.watcherImage must not be empty.";
      }
      {
        assertion = cfg.manifestName != "";
        message = "nixk3s.flux.manifestName must not be empty.";
      }
      {
        assertion = builtins.all (s: s != "") cfg.shards;
        message = "nixk3s.flux.shards must not contain empty entries.";
      }
    ];

    nixk3s.flux.manifest = controllers;
    services.k3s.manifests.${cfg.manifestName}.source = controllers;
  };
}
