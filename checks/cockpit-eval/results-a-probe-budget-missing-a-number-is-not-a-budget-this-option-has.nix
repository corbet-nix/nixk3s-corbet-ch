# SPDX-License-Identifier: MIT OR Apache-2.0
{
  with',
  lib,
  renders,
}:
!renders (with' {
  nixk3s.cockpit.surfaces.example-portal.probes.startup = lib.mkForce { periodSeconds = 3; };
})
