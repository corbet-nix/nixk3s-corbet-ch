# SPDX-License-Identifier: MIT OR Apache-2.0
{ with', failsWith }:
failsWith "must budget every probe" (with' {
  nixk3s.cockpit.surfaces.example-portal.probes.nonesuch = {
    periodSeconds = 1;
    failureThreshold = 1;
    timeoutSeconds = 1;
  };
})

# The reason is asserted rather than the refusal, because a face that must not have a probe and
# a message that does not say why is a rule somebody deletes on the next bad night.
