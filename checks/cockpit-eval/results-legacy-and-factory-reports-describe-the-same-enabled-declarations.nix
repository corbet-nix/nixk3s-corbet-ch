# SPDX-License-Identifier: MIT OR Apache-2.0
{ goodCfg }:
goodCfg.nixk3s.cockpit.clusterSlots == goodCfg.nixk3s.cockpit.slots
&& goodCfg.nixk3s.cockpit.renderedByGrammar == [ "example-portal" ]
&& goodCfg.nixk3s.cockpit.renderedDirectly == [ ]
&& goodCfg.nixk3s.cockpit.notRendered == [ ]
