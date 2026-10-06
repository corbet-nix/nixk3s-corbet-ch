# SPDX-License-Identifier: MIT OR Apache-2.0
{
  lib,
  base,
  failsWith,
}:
failsWith "takes it from nothing" (
  lib.recursiveUpdate base {
    nixk3s.cockpit.surfaces.example-portal.secrets = lib.mkForce { };
  }
)
