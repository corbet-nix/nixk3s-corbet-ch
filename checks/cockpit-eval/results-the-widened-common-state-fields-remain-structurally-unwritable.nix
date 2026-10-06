# SPDX-License-Identifier: MIT OR Apache-2.0
{
  with',
  lib,
  renders,
  widenedStateTerms,
  stateTermConfig,
}:
lib.all (term: !renders (with' (stateTermConfig term))) widenedStateTerms

# ── The guards, each with its message asserted ────────────────────────────────────────────
