# SPDX-License-Identifier: MIT OR Apache-2.0
{
  lib,
  base,
  failsWith,
}:
failsWith "no `posixIdentity` says which one" (
  lib.recursiveUpdate base {
    nixk3s.cockpit.surfaces.example-portal.posixIdentity = lib.mkForce null;
  }
)
