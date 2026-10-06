# SPDX-License-Identifier: MIT OR Apache-2.0
{
  with',
  lib,
  failsWith,
}:
failsWith "EXACTLY ONE of a claim" (with' {
  nixk3s.cockpit.surfaces.example-portal.state.appdata.hostPath = lib.mkForce null;
})
