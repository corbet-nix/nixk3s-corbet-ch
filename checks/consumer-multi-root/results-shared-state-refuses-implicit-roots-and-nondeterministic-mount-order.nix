# SPDX-License-Identifier: MIT OR Apache-2.0
{
  failsWithUsing,
  catalogueVolumeNameOf,
  mkVolumeEnv,
  volumeWith,
  sharedState,
}:
failsWithUsing (mkVolumeEnv catalogueVolumeNameOf) "every member both `subPath` and `mountOrder`" (
  volumeWith (sharedState // { plugins.subPath = null; })
)
&& failsWithUsing (mkVolumeEnv catalogueVolumeNameOf) "same `mountOrder`" (
  volumeWith (sharedState // { plugins.mountOrder = 0; })
)
