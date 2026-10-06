# SPDX-License-Identifier: MIT OR Apache-2.0
{
  with',
  renders,
  cfg,
}:
cfg.nixk3s.apps.web.state.data.hostPath == "/example/state/web"
&& cfg.nixk3s.apps.web.state.data.ownership == "site-curated"
&& !renders (with' {
  nixmulti.services.web.state.cache.emptyDir = true;
})
