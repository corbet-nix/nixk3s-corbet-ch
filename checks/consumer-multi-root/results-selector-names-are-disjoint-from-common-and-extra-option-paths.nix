# SPDX-License-Identifier: MIT OR Apache-2.0
{
  lib,
  mkSelectorConsumer,
  selectorValues,
  selectorFactoryEvaluates,
}:
selectorFactoryEvaluates (mkSelectorConsumer "nixselectorcontrol" "service" { }) (
  selectorValues "nixselectorcontrol" "service"
)
&& !selectorFactoryEvaluates (mkSelectorConsumer "nixselectorcommon" "version" { }) (
  selectorValues "nixselectorcommon" "version"
)
&& !selectorFactoryEvaluates (mkSelectorConsumer "nixselectorextra" "service" {
  extraOptions.service = lib.mkOption { type = lib.types.str; };
}) (selectorValues "nixselectorextra" "service")
