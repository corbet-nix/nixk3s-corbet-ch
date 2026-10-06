# SPDX-License-Identifier: MIT OR Apache-2.0
{ goodCfg }:
goodCfg.nixk3s.cockpit.origin == "nixk3s"
&& goodCfg.nixk3s.cockpit.project == "management"
&& !(goodCfg.nixk3s.cockpit ? clusterPlatform)
&& !(goodCfg.nixk3s.cockpit ? platform)
