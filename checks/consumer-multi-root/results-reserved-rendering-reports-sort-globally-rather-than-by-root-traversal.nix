# SPDX-License-Identifier: MIT OR Apache-2.0
{ cfg }:
cfg.nixmulti.renderedByGrammar == [
  "agent"
  "web"
]
&&
  cfg.nixmulti.renderedDirectly == [
    "vendor"
    "zz-nightly"
  ]
&&
  cfg.nixmulti.notRendered == [
    "aardvark"
    "external"
  ]
