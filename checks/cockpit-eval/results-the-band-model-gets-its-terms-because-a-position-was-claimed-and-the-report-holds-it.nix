# SPDX-License-Identifier: MIT OR Apache-2.0
{ goodCfg }:
goodCfg.nixk3s.apps.example-portal.origin == "nixk3s"
&& goodCfg.nixk3s.apps.example-portal.slot == 33
&& goodCfg.nixk3s.cockpit.slots == { example-portal = 33; }
