# SPDX-License-Identifier: MIT OR Apache-2.0
{
  with',
  lib,
  renders,
  factoryOnlyTerms,
  surfaceTermConfig,
}:
lib.all (term: !renders (with' (surfaceTermConfig term))) factoryOnlyTerms
