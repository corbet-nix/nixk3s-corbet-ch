# SPDX-License-Identifier: MIT OR Apache-2.0
{
  failsWithUsing,
  catalogueVolumeNameOf,
  mkVolumeEnv,
  volumeWith,
  sharedState,
}:
failsWithUsing (mkVolumeEnv catalogueVolumeNameOf) "unknown, self-referential, or itself-shared" (
  volumeWith (sharedState // { plugins.sharedWith = "missing"; })
)
&&
  failsWithUsing (mkVolumeEnv catalogueVolumeNameOf) "unknown, self-referential, or itself-shared"
    (volumeWith (sharedState // { logs.sharedWith = "plugins"; }))
