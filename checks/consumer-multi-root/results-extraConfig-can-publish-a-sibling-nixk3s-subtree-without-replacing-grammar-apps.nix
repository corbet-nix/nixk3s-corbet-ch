# SPDX-License-Identifier: MIT OR Apache-2.0
{
  lib,
  cfg,
  names,
}:
names (lib.attrNames cfg.nixk3s.apps) == [
  "agent"
  "web"
]
&&
  names cfg.nixk3s.consumerReport == [
    "jobs.zz-nightly"
    "services.external"
    "services.vendor"
    "services.web"
    "tools.aardvark"
    "workers.agent"
  ]
