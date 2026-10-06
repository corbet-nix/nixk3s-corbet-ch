# SPDX-License-Identifier: MIT OR Apache-2.0
{
  mkSelectorConsumer,
  selectorValues,
  selectorFactoryEvaluates,
}:
!selectorFactoryEvaluates (mkSelectorConsumer "nixinvalidplatformresolver" "service" {
  publishPlatformOptions = false;
}) (selectorValues "nixinvalidplatformresolver" "service")
