# SPDX-License-Identifier: MIT OR Apache-2.0
{
  lib,
  renders,
  names,
  addressed,
  addressedCfg,
}:
renders addressed
&&
  names (lib.attrNames addressedCfg.nixk3s.addressing.reservations) == [
    "external"
    "vendor"
  ]
&&
  addressedCfg.nixk3s.addressing.reservations.vendor == {
    slot = 71;
    origin = "nixmulti";
    note = "services.vendor, delivered as manifest by nixmulti";
  }
&&
  addressedCfg.nixk3s.addressing.reservations.external == {
    slot = 72;
    origin = "nixmulti";
    note = "services.external, delivered as reference by nixmulti";
  }
