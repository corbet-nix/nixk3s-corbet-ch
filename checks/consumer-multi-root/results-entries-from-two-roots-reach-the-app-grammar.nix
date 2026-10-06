# SPDX-License-Identifier: MIT OR Apache-2.0
{
  lib,
  cfg,
  names,
}:
cfg.nixmulti.renderedByGrammar == [
  "agent"
  "web"
]
&&
  names (lib.attrNames cfg.nixk3s.apps) == [
    "agent"
    "web"
  ]
