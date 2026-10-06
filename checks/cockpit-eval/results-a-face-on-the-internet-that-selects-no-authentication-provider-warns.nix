# SPDX-License-Identifier: MIT OR Apache-2.0
{
  lib,
  base,
  warnsWith,
}:
warnsWith "how it authenticates anybody" (
  lib.recursiveUpdate base {
    nixk3s.cockpit.surfaces.example-portal.env = lib.mkForce { TZ = "UTC"; };
  }
)
