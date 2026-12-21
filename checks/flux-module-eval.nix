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

  hasFailedAssertion =
    sys: needle: lib.any (a: !a.assertion && lib.hasInfix needle a.message) sys.config.assertions;
in
assert !(disabled.config.services.k3s.manifests ? flux);
assert enabled.config.nixk3s.flux.manifest == enabled.config.services.k3s.manifests.flux.source;
assert
  enabledNoShards.config.nixk3s.flux.manifest
  == enabledNoShards.config.services.k3s.manifests.flux.source;
assert hasFailedAssertion emptySourceImage "nixk3s.flux.sourceImage must not be empty.";
assert hasFailedAssertion emptyShard "nixk3s.flux.shards must not contain empty entries.";
pkgs.runCommand "nixk3s-flux-module-eval"
  {
    manifests = enabled.config.services.k3s.manifests.flux.source;
    noShardsManifest = enabledNoShards.config.services.k3s.manifests.flux.source;
    expectedUpstream = dummyUpstream;
    expectedSourceImage = sourceImage;
    expectedKustomizeImage = kustomizeImage;
    expectedWatcherImage = watcherImage;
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

    printf 'ok\n' > "$out"
  ''
