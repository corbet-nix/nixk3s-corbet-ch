# SPDX-License-Identifier: MIT OR Apache-2.0
{ failureCountWith, secondSurface }:
failureCountWith "anchored by 2 workloads" (secondSurface {
  namespace = "example-cockpit";
  createNamespace = true;
}) == 1
&&
  failureCountWith "slot 33 is claimed by 2 workloads" (secondSurface {
    namespace = "example-parked-cockpit";
    slot = 33;
  }) == 1
