# SPDX-License-Identifier: MIT OR Apache-2.0
{ parkedWithSlotCfg }:
parkedWithSlotCfg.nixk3s.cockpit.slots == {
  example-portal = 33;
}
&& parkedWithSlotCfg.nixk3s.cockpit.clusterSlots == { example-portal = 33; }
&& parkedWithSlotCfg.nixk3s.cockpit.renderedByGrammar == [ "example-portal" ]
