# SPDX-License-Identifier: MIT OR Apache-2.0
{ with', failsWith }:
failsWith "which the catalogue owns" (with' {
  nixk3s.cockpit.surfaces.example-portal.env.PUID = "0";
})
