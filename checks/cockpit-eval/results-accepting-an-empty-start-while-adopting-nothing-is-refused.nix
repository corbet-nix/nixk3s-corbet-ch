# SPDX-License-Identifier: MIT OR Apache-2.0
{
  lib,
  failsWith,
  acceptedEmptyStart,
}:
failsWith "is not adopting anything" (
  lib.recursiveUpdate (acceptedEmptyStart "the live volume already carries this backing") {
    nixk3s.cockpit.surfaces.example-portal.adopt = lib.mkForce false;
  }
)
