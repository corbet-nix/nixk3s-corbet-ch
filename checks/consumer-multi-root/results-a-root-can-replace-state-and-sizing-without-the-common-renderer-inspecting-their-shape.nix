# SPDX-License-Identifier: MIT OR Apache-2.0
{ lib, cfg }:
builtins.hasAttr "agent-config" cfg.nixk3s.apps.agent.state
&& !(builtins.hasAttr "config" cfg.nixk3s.apps.agent.state)
&& cfg.nixk3s.apps.agent.state."agent-config".secret == "example-agent-config"
&& cfg.nixk3s.apps.agent.state."agent-config".ownership == "site-curated"
&&
  cfg.nixk3s.apps.agent.resources.requests == {
    cpu = "25m";
    memory = "32Mi";
  }
&& cfg.nixk3s.apps.agent.resources.limits == { memory = "128Mi"; }
&& builtins.hasAttr "agent-config" cfg.nixk3s.apps.agent.companions.telemetry.mounts
&&
  cfg.nixk3s.apps.agent.companions.telemetry.resources.requests == {
    cpu = "5m";
    memory = "8Mi";
  }
&& builtins.hasAttr "agent-config" (lib.head cfg.nixk3s.apps.agent.init).mounts
