# SPDX-License-Identifier: MIT OR Apache-2.0
{
  lib,
  base,
  warnsWith,
}:
warnsWith "nothing brings it back" (
  lib.recursiveUpdate base { nixk3s.cockpit.surfaces.example-portal.wake = lib.mkForce null; }
)
