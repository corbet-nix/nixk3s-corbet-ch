# SPDX-License-Identifier: MIT OR Apache-2.0
{
  with',
  configOf,
  cfg,
}:
!(cfg.nixk3s.apps ? parked)
&& (configOf (with' {
  nixmulti.services.parked = {
    enable = true;
    version = "1.0.0";
  };
})).nixk3s.apps
  ? parked
