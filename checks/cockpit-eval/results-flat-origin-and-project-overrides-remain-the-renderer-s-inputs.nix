# SPDX-License-Identifier: MIT OR Apache-2.0
{ overriddenPlatformCfg }:
overriddenPlatformCfg.nixk3s.apps.example-portal.origin == "example-cockpit-origin"
&&
  overriddenPlatformCfg.nixk3s.cockpit.surfaces.example-parked-portal.project
  == "example-cockpit-project"

# ── What the module IS: a translator over a grammar it carries ────────────────────────────
