# SPDX-License-Identifier: MIT OR Apache-2.0
{ failsWith, secondSurface }:
failsWith "slot 33 is claimed by 2 workloads" (secondSurface {
  namespace = "example-parked-cockpit";
  slot = 33;
})
