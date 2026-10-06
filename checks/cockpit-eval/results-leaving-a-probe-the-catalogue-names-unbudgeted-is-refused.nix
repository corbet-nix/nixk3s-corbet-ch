# SPDX-License-Identifier: MIT OR Apache-2.0
{
  lib,
  base,
  failsWith,
}:
failsWith "must budget every probe" (
  lib.recursiveUpdate base {
    nixk3s.cockpit.surfaces.example-portal.probes = lib.mkForce {
      startup = {
        periodSeconds = 3;
        failureThreshold = 40;
        timeoutSeconds = 5;
      };
    };
  }
)
