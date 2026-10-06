# SPDX-License-Identifier: MIT OR Apache-2.0
{ with', failsWith }:
failsWith "nothing here refuses one" (with' {
  nixk3s.cockpit.surfaces.example-portal.state.appdata.emptyStartAccepted =
    "an acknowledgement of a risk nobody is taking";
})

# ── The probe split, in the failing direction ─────────────────────────────────────────────
