# SPDX-License-Identifier: MIT OR Apache-2.0
{ cfg }:
cfg.nixk3s.apps.web.namespace == "example-control"
&& cfg.nixk3s.apps.agent.namespace == "example-execution"
&& cfg.applications.zz-nightly.namespace == "example-control"
