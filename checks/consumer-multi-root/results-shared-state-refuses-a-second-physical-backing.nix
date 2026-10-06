# SPDX-License-Identifier: MIT OR Apache-2.0
{
  failsWithUsing,
  catalogueVolumeNameOf,
  mkVolumeEnv,
  volumeWith,
  sharedState,
}:
failsWithUsing (mkVolumeEnv catalogueVolumeNameOf) "both a `sharedWith` target and physical" (
  volumeWith (sharedState // { plugins.hostPath = "/example/duplicate"; })
)
