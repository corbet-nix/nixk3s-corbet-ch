# SPDX-License-Identifier: MIT OR Apache-2.0
{
  lib,
  mkSelectorConsumer,
  selectorValues,
  selectorFactoryEvaluates,
}:
!selectorFactoryEvaluates (mkSelectorConsumer "nixinvalidplatformcollision" "service" {
  extraPlatformOptions.project = lib.mkOption { type = lib.types.str; };
}) (selectorValues "nixinvalidplatformcollision" "service")
