# SPDX-License-Identifier: MIT OR Apache-2.0
{
  renders,
  cfg,
  withoutWorkerVersion,
}:
cfg.nixmulti.workers.agent.version == "2.0.0"
&& cfg.nixk3s.apps.agent.image == "registry.example.com/example-org/agent:2.0.0"
&& !renders withoutWorkerVersion
