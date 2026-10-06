# SPDX-License-Identifier: MIT OR Apache-2.0
{
  lib,
  nixidy,
  flatPlatformCfg,
}:
!(flatPlatformCfg.nixflatplatform ? clusterPlatform)
&& lib.any (
  a:
  a.assertion
  && a.message == "fixture: a flat domain platform must not publish nested platform options"
) flatPlatformCfg.nixidy.assertions
&& flatPlatformCfg.nixk3s.apps.one.namespace == "example-flat-platform"
&& flatPlatformCfg.nixk3s.apps.one.project == "example-flat-project"
