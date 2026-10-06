# SPDX-License-Identifier: MIT OR Apache-2.0
{
  with',
  failsWith,
  oneManifest,
}:
failsWith "is a reference and carries manifests" (with' {
  nixmulti.services.external.manifests = [ oneManifest ];
})
