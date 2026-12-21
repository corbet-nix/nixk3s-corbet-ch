# SPDX-License-Identifier: MIT OR Apache-2.0
{
  pkgs,
  lib,
  system,
  ciliumDatapathModule,
}:

let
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
        ciliumDatapathModule
        baseStub
        extraModule
      ];
    };

  absent = evalSystem { };

  disabled = evalSystem {
    nixk3s.ciliumDatapath.enable = false;
  };

  enabled = evalSystem {
    nixk3s.ciliumDatapath.enable = true;
  };
in
assert enabled.config.boot.kernel.sysctl."net.ipv4.conf.default.rp_filter" == 0;
assert enabled.config.boot.kernel.sysctl."net.ipv4.conf.all.rp_filter" == 0;
assert !(absent.config.boot.kernel.sysctl ? "net.ipv4.conf.default.rp_filter");
assert !(absent.config.boot.kernel.sysctl ? "net.ipv4.conf.all.rp_filter");
assert !(disabled.config.boot.kernel.sysctl ? "net.ipv4.conf.default.rp_filter");
assert !(disabled.config.boot.kernel.sysctl ? "net.ipv4.conf.all.rp_filter");
pkgs.runCommand "nixk3s-cilium-datapath-module-eval" { } ''
  set -eu
  printf 'ok\n' > "$out"
''
