# SPDX-License-Identifier: MIT OR Apache-2.0
{
  with',
  failsWith,
  oneManifest,
}:
failsWith "Application option key `web`" (with' {
  nixmulti.services.shadow = {
    service = "vendor";
    objectName = "web";
    generatedManifests = [ oneManifest ];
  };
})
