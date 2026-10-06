# SPDX-License-Identifier: MIT OR Apache-2.0
{ nestedCfg }:
nestedCfg.nixnested.cluster.applications.one.service == "only"
&& !(nestedCfg.nixnested ? applications)
&& nestedCfg.nixnested.hostSurface == "preserved sibling"
&& nestedCfg.nixk3s.apps.one.image == "registry.example.com/example-org/selector-fixture:1.0.0"
