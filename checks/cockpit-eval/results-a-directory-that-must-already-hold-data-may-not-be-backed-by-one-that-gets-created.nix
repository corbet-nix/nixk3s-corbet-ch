# SPDX-License-Identifier: MIT OR Apache-2.0
{ with', failsWith }:
failsWith "must already hold data" (with' {
  nixk3s.cockpit.surfaces.example-portal.state.appdata.hostPathType = "DirectoryOrCreate";
})

# ── The ONE waivable refusal, and the three fences that keep it from becoming a setting ────
# A live object carries the backing it was created with. Writing the safe value is a manifest
# change, and on this face that is a stop-then-start against a single-writer database — so an
# adoption that cannot say "not yet" is an adoption that never happens, and the object stays
# declared somewhere nothing counts it.
