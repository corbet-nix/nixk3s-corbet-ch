# SPDX-License-Identifier: MIT OR Apache-2.0
{ failsWith, secondSurface }:
failsWith "anchored by 2 workloads" (secondSurface {
  namespace = "example-cockpit";
  createNamespace = true;
})
