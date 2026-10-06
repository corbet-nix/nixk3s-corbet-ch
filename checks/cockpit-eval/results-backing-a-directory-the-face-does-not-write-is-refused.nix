# SPDX-License-Identifier: MIT OR Apache-2.0
{ with', failsWith }:
failsWith "must back every directory it writes" (with' {
  nixk3s.cockpit.surfaces.example-portal.state.nonesuch.hostPath = "/example/nope";
})
