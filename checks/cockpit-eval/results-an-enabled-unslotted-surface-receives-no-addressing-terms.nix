# SPDX-License-Identifier: MIT OR Apache-2.0
{ unslottedCfg }:
unslottedCfg.nixk3s.apps.example-parked-portal.origin == null
&& unslottedCfg.nixk3s.apps.example-parked-portal.slot == null

# ── Unwritable, not merely refused ────────────────────────────────────────────────────────
