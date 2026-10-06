# SPDX-License-Identifier: MIT OR Apache-2.0
{ goodCfg }:
goodCfg.nixk3s.apps.example-portal.probes.startup.path == "/"
&& goodCfg.nixk3s.apps.example-portal.probes.startup.port == "http"
&& goodCfg.nixk3s.apps.example-portal.probes.startup.failureThreshold == 40
&& goodCfg.nixk3s.apps.example-portal.probes.startup.initialDelaySeconds == 0
&& goodCfg.nixk3s.apps.example-portal.probes.readiness.periodSeconds == 5
&& goodCfg.nixk3s.apps.example-portal.probes.liveness == null
