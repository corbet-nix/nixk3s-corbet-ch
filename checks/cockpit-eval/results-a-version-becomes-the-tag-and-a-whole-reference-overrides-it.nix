# SPDX-License-Identifier: MIT OR Apache-2.0
{
  lib,
  base,
  mkEnv,
  goodCfg,
}:
lib.hasInfix "@sha256:" goodCfg.nixk3s.apps.example-portal.image
&&
  (mkEnv (
    lib.recursiveUpdate base {
      nixk3s.cockpit.surfaces.example-portal.image = lib.mkForce null;
    }
  )).config.nixk3s.apps.example-portal.image == "ghcr.io/homarr-labs/homarr:0.0.0"
