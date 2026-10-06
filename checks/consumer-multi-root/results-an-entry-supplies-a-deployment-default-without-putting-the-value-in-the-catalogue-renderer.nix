# SPDX-License-Identifier: MIT OR Apache-2.0
{
  with',
  configOf,
  cfg,
}:
cfg.nixk3s.apps.web.exposure == "nb"
&&
  (configOf (with' {
    nixmulti.services.web.exposure = "public";
  })).nixk3s.apps.web.exposure == "public"
