# SPDX-License-Identifier: MIT OR Apache-2.0
{
  lib,
  base,
  failsWith,
}:
failsWith "must back every directory it writes" (
  lib.recursiveUpdate base {
    nixk3s.cockpit.surfaces.example-portal.state = lib.mkForce { };
  }
)
