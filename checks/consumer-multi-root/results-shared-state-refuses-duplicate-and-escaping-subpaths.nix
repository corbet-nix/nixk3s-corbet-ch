# SPDX-License-Identifier: MIT OR Apache-2.0
{
  failsWithUsing,
  catalogueVolumeNameOf,
  mkVolumeEnv,
  volumeWith,
  sharedState,
}:
failsWithUsing (mkVolumeEnv catalogueVolumeNameOf) "same subPath" (
  volumeWith (sharedState // { plugins.subPath = "userfiles"; })
)
&& failsWithUsing (mkVolumeEnv catalogueVolumeNameOf) "unsafe `subPath`" (
  volumeWith (sharedState // { plugins.subPath = "../plugins"; })
)
