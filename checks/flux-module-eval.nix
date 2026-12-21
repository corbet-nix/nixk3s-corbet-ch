# SPDX-License-Identifier: MIT OR Apache-2.0
{
  pkgs,
  lib,
  system,
  fluxModule,
}:

let
  dummyUpstream = pkgs.writeText "install.yaml" "---\n";

  stubFluxcut = pkgs.writeShellScriptBin "fluxcut" ''
    test -e "$1" || exit 1
    {
      printf '%s\n' "$1"
      printf '%s\n' "$3"
      printf '%s\n' "$4"
      printf '%s\n' "$5"
      shift 5
      for shard in "$@"; do
        printf '%s\n' "$shard"
      done
    } > "$2"
  '';

  dummyKeyring = pkgs.writeText "keyring.yaml" "---\n";

  dummyWorkloads = pkgs.runCommand "dummy-workloads" { } "mkdir -p $out";

  # Nix path literals (not derivations): these exercise string-context
  # preservation. A `toString` on the option value drops the context that
  # copies the path into the store, so the sandboxed build cannot see it.
  pathKeyring = ./flux-fixture-keyring.yaml;

  pathWorkloads = ./flux-fixture-workloads;

  pathUpstream = ./flux-fixture-install.yaml;

  stubFluxkeys = pkgs.writeShellScriptBin "fluxkeys" ''
    for arg in "$@"; do
      case "$arg" in
        --flux-secret | --namespace | --secret-name | --from-keyring | --output) ;;
        "$out" | "<OUT>") ;;
        /*)
          test -e "$arg" || exit 1
          ;;
      esac
    done
    out=""
    args=()
    while [ $# -gt 0 ]; do
      case "$1" in
        --output)
          out="$2"
          args+=("$1")
          args+=("<OUT>")
          shift 2
          ;;
        *)
          args+=("$1")
          shift
          ;;
      esac
    done
    printf '%s\n' "''${args[@]}" > "$out"
  '';

  sourceImage = "example.invalid/source:v1@sha256:aaaa";
  kustomizeImage = "example.invalid/kustomize:v1@sha256:bbbb";
  watcherImage = "example.invalid/watcher:v1@sha256:cccc";

  baseStub = {
    fileSystems."/" = {
      device = "nodev";
      fsType = "tmpfs";
    };
    boot.loader.grub = {
      enable = true;
      devices = [ "nodev" ];
    };
    networking.hostName = "example-node";
    system.stateVersion = "25.05";
  };

  evalSystem =
    extraModule:
    lib.nixosSystem {
      inherit system;
      modules = [
        fluxModule
        baseStub
        extraModule
      ];
    };

  enabledBase = {
    enable = true;
    fluxcutPackage = stubFluxcut;
    version = "2.9.6";
    upstreamManifest = dummyUpstream;
    sourceImage = sourceImage;
    kustomizeImage = kustomizeImage;
    watcherImage = watcherImage;
  };

  disabled = evalSystem {
    nixk3s.flux.enable = false;
  };

  enabled = evalSystem {
    nixk3s.flux = enabledBase // {
      shards = [
        "edge-a"
        "edge-b:mgr1,mgr2"
      ];
    };
  };

  enabledNoShards = evalSystem {
    nixk3s.flux = enabledBase // {
      shards = [ ];
    };
  };

  emptySourceImage = evalSystem {
    nixk3s.flux = enabledBase // {
      sourceImage = "";
      shards = [ "edge-a" ];
    };
  };

  emptyShard = evalSystem {
    nixk3s.flux = enabledBase // {
      shards = [ "" ];
    };
  };

  enabledWithKeyring = evalSystem {
    nixk3s.flux = enabledBase // {
      shards = [ ];
      signers = {
        enable = true;
        fluxkeysPackage = stubFluxkeys;
        keyringFile = dummyKeyring;
      };
    };
  };

  enabledWithWorkloads = evalSystem {
    nixk3s.flux = enabledBase // {
      shards = [ ];
      signers = {
        enable = true;
        fluxkeysPackage = stubFluxkeys;
        workloadsDir = dummyWorkloads;
        namespace = "gitops";
      };
    };
  };

  enabledWithPathKeyring = evalSystem {
    nixk3s.flux = enabledBase // {
      shards = [ ];
      upstreamManifest = pathUpstream;
      signers = {
        enable = true;
        fluxkeysPackage = stubFluxkeys;
        keyringFile = pathKeyring;
      };
    };
  };

  enabledWithPathWorkloads = evalSystem {
    nixk3s.flux = enabledBase // {
      shards = [ ];
      upstreamManifest = pathUpstream;
      signers = {
        enable = true;
        fluxkeysPackage = stubFluxkeys;
        workloadsDir = pathWorkloads;
        namespace = "gitops";
      };
    };
  };

  neitherKeyringNorWorkloads = evalSystem {
    nixk3s.flux = enabledBase // {
      shards = [ ];
      signers = {
        enable = true;
        fluxkeysPackage = stubFluxkeys;
      };
    };
  };

  bothKeyringAndWorkloads = evalSystem {
    nixk3s.flux = enabledBase // {
      shards = [ ];
      signers = {
        enable = true;
        fluxkeysPackage = stubFluxkeys;
        keyringFile = dummyKeyring;
        workloadsDir = dummyWorkloads;
      };
    };
  };

  emptySignersNamespace = evalSystem {
    nixk3s.flux = enabledBase // {
      shards = [ ];
      signers = {
        enable = true;
        fluxkeysPackage = stubFluxkeys;
        keyringFile = dummyKeyring;
        namespace = "";
      };
    };
  };

  collidingSignersManifestName = evalSystem {
    nixk3s.flux = enabledBase // {
      shards = [ ];
      signers = {
        enable = true;
        fluxkeysPackage = stubFluxkeys;
        keyringFile = dummyKeyring;
        manifestName = "flux";
      };
    };
  };

  hasFailedAssertion =
    sys: needle: lib.any (a: !a.assertion && lib.hasInfix needle a.message) sys.config.assertions;
in
assert !(disabled.config.services.k3s.manifests ? flux);
assert !(enabled.config.services.k3s.manifests ? "flux-system-signers");
assert enabled.config.nixk3s.flux.manifest == enabled.config.services.k3s.manifests.flux.source;
assert
  enabledNoShards.config.nixk3s.flux.manifest
  == enabledNoShards.config.services.k3s.manifests.flux.source;
assert hasFailedAssertion emptySourceImage "nixk3s.flux.sourceImage must not be empty.";
assert hasFailedAssertion emptyShard "nixk3s.flux.shards must not contain empty entries.";
assert
  enabledWithKeyring.config.nixk3s.flux.signers.manifest
  == enabledWithKeyring.config.services.k3s.manifests."flux-system-signers".source;
assert enabledWithWorkloads.config.nixk3s.flux.signers.namespace == "gitops";
assert enabledWithWorkloads.config.nixk3s.flux.signers.manifestName == "gitops-signers";
assert enabledWithWorkloads.config.nixk3s.flux.signers.secretName == "gitops-signers";
assert
  enabledWithWorkloads.config.nixk3s.flux.signers.manifest
  == enabledWithWorkloads.config.services.k3s.manifests."gitops-signers".source;
assert
  enabledWithPathKeyring.config.nixk3s.flux.signers.manifest
  == enabledWithPathKeyring.config.services.k3s.manifests."flux-system-signers".source;
assert
  enabledWithPathWorkloads.config.nixk3s.flux.signers.manifest
  == enabledWithPathWorkloads.config.services.k3s.manifests."gitops-signers".source;
assert hasFailedAssertion neitherKeyringNorWorkloads
  "nixk3s.flux.signers requires exactly one of keyringFile or workloadsDir.";
assert hasFailedAssertion bothKeyringAndWorkloads
  "nixk3s.flux.signers requires exactly one of keyringFile or workloadsDir.";
assert hasFailedAssertion emptySignersNamespace "nixk3s.flux.signers.namespace must not be empty.";
assert hasFailedAssertion collidingSignersManifestName
  "nixk3s.flux.signers.manifestName must differ from nixk3s.flux.manifestName.";
pkgs.runCommand "nixk3s-flux-module-eval"
  {
    manifests = enabled.config.services.k3s.manifests.flux.source;
    noShardsManifest = enabledNoShards.config.services.k3s.manifests.flux.source;
    keyringManifest = enabledWithKeyring.config.services.k3s.manifests."flux-system-signers".source;
    workloadsManifest = enabledWithWorkloads.config.services.k3s.manifests."gitops-signers".source;
    pathKeyringManifest =
      enabledWithPathKeyring.config.services.k3s.manifests."flux-system-signers".source;
    pathWorkloadsManifest =
      enabledWithPathWorkloads.config.services.k3s.manifests."gitops-signers".source;
    pathUpstreamManifest = enabledWithPathKeyring.config.services.k3s.manifests.flux.source;
    expectedPathKeyring = pathKeyring;
    expectedPathWorkloads = pathWorkloads;
    expectedPathUpstream = pathUpstream;
    expectedUpstream = dummyUpstream;
    expectedSourceImage = sourceImage;
    expectedKustomizeImage = kustomizeImage;
    expectedWatcherImage = watcherImage;
    expectedKeyring = dummyKeyring;
    expectedWorkloads = dummyWorkloads;
  }
  ''
    set -euo pipefail

    test "$(sed -n '1p' "$manifests")" = "$expectedUpstream"
    test "$(sed -n '2p' "$manifests")" = "$expectedSourceImage"
    test "$(sed -n '3p' "$manifests")" = "$expectedKustomizeImage"
    test "$(sed -n '4p' "$manifests")" = "$expectedWatcherImage"
    test "$(sed -n '5p' "$manifests")" = "edge-a"
    test "$(sed -n '6p' "$manifests")" = "edge-b:mgr1,mgr2"
    test "$(wc -l < "$manifests")" -eq 6

    test "$(wc -l < "$noShardsManifest")" -eq 4

    test "$(sed -n '1p' "$keyringManifest")" = "--flux-secret"
    test "$(sed -n '2p' "$keyringManifest")" = "--namespace"
    test "$(sed -n '3p' "$keyringManifest")" = "flux-system"
    test "$(sed -n '4p' "$keyringManifest")" = "--secret-name"
    test "$(sed -n '5p' "$keyringManifest")" = "flux-system-signers"
    test "$(sed -n '6p' "$keyringManifest")" = "--from-keyring"
    test "$(sed -n '7p' "$keyringManifest")" = "$expectedKeyring"
    test "$(sed -n '8p' "$keyringManifest")" = "--output"
    test "$(sed -n '9p' "$keyringManifest")" = "<OUT>"
    test "$(wc -l < "$keyringManifest")" -eq 9

    test "$(sed -n '1p' "$workloadsManifest")" = "--flux-secret"
    test "$(sed -n '2p' "$workloadsManifest")" = "--namespace"
    test "$(sed -n '3p' "$workloadsManifest")" = "gitops"
    test "$(sed -n '4p' "$workloadsManifest")" = "--secret-name"
    test "$(sed -n '5p' "$workloadsManifest")" = "gitops-signers"
    test "$(sed -n '6p' "$workloadsManifest")" = "--output"
    test "$(sed -n '7p' "$workloadsManifest")" = "<OUT>"
    test "$(sed -n '8p' "$workloadsManifest")" = "$expectedWorkloads"
    test "$(wc -l < "$workloadsManifest")" -eq 8

    test "$(sed -n '1p' "$pathKeyringManifest")" = "--flux-secret"
    test "$(sed -n '2p' "$pathKeyringManifest")" = "--namespace"
    test "$(sed -n '3p' "$pathKeyringManifest")" = "flux-system"
    test "$(sed -n '4p' "$pathKeyringManifest")" = "--secret-name"
    test "$(sed -n '5p' "$pathKeyringManifest")" = "flux-system-signers"
    test "$(sed -n '6p' "$pathKeyringManifest")" = "--from-keyring"
    test "$(sed -n '7p' "$pathKeyringManifest")" = "$expectedPathKeyring"
    test "$(sed -n '8p' "$pathKeyringManifest")" = "--output"
    test "$(sed -n '9p' "$pathKeyringManifest")" = "<OUT>"
    test "$(wc -l < "$pathKeyringManifest")" -eq 9
    test -e "$(sed -n '7p' "$pathKeyringManifest")"

    test "$(sed -n '1p' "$pathWorkloadsManifest")" = "--flux-secret"
    test "$(sed -n '2p' "$pathWorkloadsManifest")" = "--namespace"
    test "$(sed -n '3p' "$pathWorkloadsManifest")" = "gitops"
    test "$(sed -n '4p' "$pathWorkloadsManifest")" = "--secret-name"
    test "$(sed -n '5p' "$pathWorkloadsManifest")" = "gitops-signers"
    test "$(sed -n '6p' "$pathWorkloadsManifest")" = "--output"
    test "$(sed -n '7p' "$pathWorkloadsManifest")" = "<OUT>"
    test "$(sed -n '8p' "$pathWorkloadsManifest")" = "$expectedPathWorkloads"
    test "$(wc -l < "$pathWorkloadsManifest")" -eq 8
    test -e "$(sed -n '8p' "$pathWorkloadsManifest")"

    test "$(sed -n '1p' "$pathUpstreamManifest")" = "$expectedPathUpstream"
    test -e "$(sed -n '1p' "$pathUpstreamManifest")"

    printf 'ok\n' > "$out"
  ''
