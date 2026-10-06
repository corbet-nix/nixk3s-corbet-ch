# SPDX-License-Identifier: MIT OR Apache-2.0
{ with', renders }:
!renders (with' {
  nixk3s.cockpit.surfaces.example-portal.face = "nonesuch";
})
