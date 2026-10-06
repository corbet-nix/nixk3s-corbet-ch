# SPDX-License-Identifier: MIT OR Apache-2.0
{
  renders,
  claimBacked,
  claimBackedCfg,
}:
renders claimBacked
&& claimBackedCfg.nixk3s.apps.example-portal.state.appdata.claim == "example-portal-data"
&& claimBackedCfg.nixk3s.apps.example-portal.state.appdata.hostPath == null
