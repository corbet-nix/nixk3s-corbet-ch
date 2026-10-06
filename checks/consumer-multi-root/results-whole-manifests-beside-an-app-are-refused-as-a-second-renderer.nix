# SPDX-License-Identifier: MIT OR Apache-2.0
{
  with',
  failsWith,
  oneManifest,
}:
failsWith "two authorities" (with' {
  nixmulti.services.web.manifests = [ oneManifest ];
})
