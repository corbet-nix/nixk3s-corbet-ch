# SPDX-License-Identifier: MIT OR Apache-2.0
{ cfg }:
cfg.nixmulti.notRendered == [
  "aardvark"
  "external"
]
&& !(cfg.applications ? external)
&& !(cfg.applications ? aardvark)
&& !(cfg.nixk3s.apps ? external)
&& !(cfg.nixk3s.apps ? aardvark)
