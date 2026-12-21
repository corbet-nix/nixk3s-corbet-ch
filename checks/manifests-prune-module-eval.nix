# SPDX-License-Identifier: MIT OR Apache-2.0
{
  pkgs,
  lib,
  system,
  manifestsPruneModule,
}:

let
  defaultDir = "/var/lib/rancher/k3s/server/manifests";
  testDir = "/tmp/nixk3s-prune-test";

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
        manifestsPruneModule
        baseStub
        extraModule
      ];
    };

  sopsMockModule = { lib, ... }: {
    options.sops = {
      templates = lib.mkOption {
        type = lib.types.attrsOf (
          lib.types.submodule {
            options.path = lib.mkOption { type = lib.types.str; };
          }
        );
        default = { };
      };
      secrets = lib.mkOption {
        type = lib.types.attrsOf (
          lib.types.submodule {
            options.path = lib.mkOption { type = lib.types.str; };
          }
        );
        default = { };
      };
    };
  };

  disabled = evalSystem {
    nixk3s.manifestsPrune.enable = false;
  };

  enabled = evalSystem {
    imports = [ sopsMockModule ];
    nixk3s.manifestsPrune.enable = true;
    systemd.tmpfiles.settings."10-k3s" = {
      "${defaultDir}/kept.yaml"."L+".argument = "/run/kept-stand-in.yaml";
      "${defaultDir}/dropped.yaml" = { };
      "${defaultDir}/sub/nested.yaml"."L+".argument = "/run/nested-stand-in.yaml";
    };
    systemd.tmpfiles.rules = [
      "L+ ${defaultDir}/secret.yaml - - - - /run/secret-stand-in.yaml"
      "L+ '${defaultDir}/quoted.yaml' - - - - /run/quoted-stand-in.yaml"
    ];
    sops.templates.rendered.path = "${defaultDir}/sops-rendered.yaml";
    sops.secrets.other.path = "/run/secrets/other";
  };

  unit = enabled.config.systemd.services.k3s-manifests-prune;

  relativeDir = evalSystem {
    nixk3s.manifestsPrune = {
      enable = true;
      manifestsDir = "relative/manifests";
    };
  };

  trailingSlashDir = evalSystem {
    nixk3s.manifestsPrune = {
      enable = true;
      manifestsDir = "${defaultDir}/";
    };
  };

  behavioral = evalSystem {
    nixk3s.manifestsPrune = {
      enable = true;
      manifestsDir = testDir;
    };
    systemd.tmpfiles.settings."10-k3s" = {
      "${testDir}/kept.yaml"."L+".argument = "/tmp/prune-targets/kept.yaml";
    };
    systemd.tmpfiles.rules = [
      "L+ ${testDir}/secret.yaml - - - - /tmp/prune-targets/secret.yaml"
    ];
  };

  behaviorUnit = behavioral.config.systemd.services.k3s-manifests-prune;

  hasFailedAssertion =
    sys: needle: lib.any (a: (!a.assertion) && lib.hasInfix needle a.message) sys.config.assertions;
in
assert !(disabled.config.systemd.services ? k3s-manifests-prune);
assert
  enabled.config.nixk3s.manifestsPrune.declared == [
    "kept.yaml"
    "quoted.yaml"
    "secret.yaml"
    "sops-rendered.yaml"
  ];
assert unit.before == [ "k3s.service" ];
assert lib.elem "systemd-tmpfiles-setup.service" unit.after;
assert lib.elem "systemd-tmpfiles-resetup.service" unit.after;
assert unit.serviceConfig.Type == "oneshot";
assert unit.serviceConfig.RemainAfterExit == true;
assert hasFailedAssertion relativeDir "nixk3s.manifestsPrune.manifestsDir";
assert hasFailedAssertion trailingSlashDir "nixk3s.manifestsPrune.manifestsDir";
pkgs.runCommand "nixk3s-manifests-prune-module-eval"
  {
    nativeBuildInputs = [
      pkgs.gnugrep
      pkgs.coreutils
    ];
    execStart = behaviorUnit.serviceConfig.ExecStart;
  }
  ''
    set -eu
    mkdir -p /tmp/prune-targets
    printf 'kept\n' > /tmp/prune-targets/kept.yaml
    printf 'secret\n' > /tmp/prune-targets/secret.yaml
    printf 'stale\n' > /tmp/prune-targets/stale.yaml
    mkdir -p ${testDir}
    ln -s /tmp/prune-targets/kept.yaml ${testDir}/kept.yaml
    ln -s /tmp/prune-targets/secret.yaml ${testDir}/secret.yaml
    ln -s /tmp/prune-targets/stale.yaml ${testDir}/stale.yaml
    ln -s /nonexistent/gone.yaml ${testDir}/gone.yaml
    ln -s /tmp/prune-targets/stale.yaml ${testDir}/.hidden.yaml
    printf 'own\n' > ${testDir}/ccm.yaml
    mkdir -p ${testDir}/metrics-server

    output="$("$execStart")"
    printf '%s\n' "$output"

    test ! -L ${testDir}/stale.yaml
    test ! -L ${testDir}/gone.yaml
    test ! -L ${testDir}/.hidden.yaml
    test -L ${testDir}/kept.yaml
    test -L ${testDir}/secret.yaml
    test -f ${testDir}/ccm.yaml
    test ! -L ${testDir}/ccm.yaml
    test -d ${testDir}/metrics-server

    printf '%s\n' "$output" | grep -q "removing undeclared add-on link gone.yaml"
    printf '%s\n' "$output" | grep -q "removing undeclared add-on link stale.yaml"

    mv ${testDir} /tmp/nixk3s-prune-test-moved
    "$execStart"

    printf 'ok\n' > "$out"
  ''
