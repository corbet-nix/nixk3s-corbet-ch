# SPDX-License-Identifier: MIT OR Apache-2.0
{
  config,
  lib,
  ...
}:

let
  cfg = config.nixk3s.ciliumDatapath;
in
{
  options.nixk3s.ciliumDatapath.enable = lib.mkEnableOption "Cilium datapath prerequisite sysctls (rp_filter = 0)";

  config = lib.mkIf cfg.enable {
    boot.kernel.sysctl = {
      # Unnumbered pod veths require rp_filter = 0 on all and default
      # interfaces; any nonzero value black-holes pod-to-host traffic.
      # Effective rp_filter is max(conf.all, conf.<iface>), so all must be 0
      # as well, and default is the value newly created interfaces inherit.
      "net.ipv4.conf.default.rp_filter" = 0;
      "net.ipv4.conf.all.rp_filter" = 0;
    };
  };
}
