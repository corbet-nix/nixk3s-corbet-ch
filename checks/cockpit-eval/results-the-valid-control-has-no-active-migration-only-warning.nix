# SPDX-License-Identifier: MIT OR Apache-2.0
{
  lib,
  nixidy,
  goodCfg,
}:
lib.filter (warning: warning.when) goodCfg.nixidy.warnings == [ ]
