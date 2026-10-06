# SPDX-License-Identifier: MIT OR Apache-2.0
{
  failsWithUsing,
  volumeValues,
  mkVolumeEnv,
}:
failsWithUsing (mkVolumeEnv (_context: _key: "same")) "onto one volume name" volumeValues
