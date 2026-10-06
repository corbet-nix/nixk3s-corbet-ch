# SPDX-License-Identifier: MIT OR Apache-2.0
{
  lib,
  base,
  warningCountWith,
  acceptedEmptyStart,
}:
warningCountWith "nothing brings it back" (
  lib.recursiveUpdate base {
    nixk3s.cockpit.surfaces.example-portal.wake = lib.mkForce null;
  }
) == 1
&&
  warningCountWith "how it authenticates anybody" (
    lib.recursiveUpdate base {
      nixk3s.cockpit.surfaces.example-portal.env = lib.mkForce { TZ = "UTC"; };
    }
  ) == 1
&&
  warningCountWith "starts against an EMPTY `appdata`" (
    acceptedEmptyStart "the live volume already carries this backing"
  ) == 1
