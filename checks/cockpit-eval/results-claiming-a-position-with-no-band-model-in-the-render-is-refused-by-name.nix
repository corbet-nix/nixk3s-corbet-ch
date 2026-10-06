# SPDX-License-Identifier: MIT OR Apache-2.0
{
  mkEnvNoBandModel,
  failsWithIn,
  aloneWith,
}:
failsWithIn mkEnvNoBandModel "the band model is not part of this render" (aloneWith {
  slot = 33;
})

# ── The warnings, which are not refusals ──────────────────────────────────────────────────
# Both are real mistakes and neither is an eval error, for the same reason: what a cluster
# routes and what sits in front of a face are things one deployment can see and this repository
# cannot.
