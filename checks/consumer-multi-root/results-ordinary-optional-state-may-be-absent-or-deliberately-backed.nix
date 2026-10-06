# SPDX-License-Identifier: MIT OR Apache-2.0
{
  with',
  renders,
  cfg,
}:
!(cfg.nixmulti.services.web.state ? cache)
&& renders (with' {
  nixmulti.services.web.state.cache.hostPath = "/example/cache/web";
})
