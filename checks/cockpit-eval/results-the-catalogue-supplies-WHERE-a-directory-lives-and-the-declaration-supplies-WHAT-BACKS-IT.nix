# SPDX-License-Identifier: MIT OR Apache-2.0
{ goodCfg }:
goodCfg.nixk3s.apps.example-portal.state.appdata.mountPath == "/appdata"
&& goodCfg.nixk3s.apps.example-portal.state.appdata.hostPath == "/example/state/example-portal"
