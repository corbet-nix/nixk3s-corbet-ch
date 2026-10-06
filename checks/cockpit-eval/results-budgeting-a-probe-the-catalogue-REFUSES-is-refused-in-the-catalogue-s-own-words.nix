# SPDX-License-Identifier: MIT OR Apache-2.0
{ with', failsWith }:
failsWith "kill it mid-write against a single-writer database" (with' {
  nixk3s.cockpit.surfaces.example-portal.probes.liveness = {
    periodSeconds = 10;
    failureThreshold = 3;
    timeoutSeconds = 1;
  };
})
