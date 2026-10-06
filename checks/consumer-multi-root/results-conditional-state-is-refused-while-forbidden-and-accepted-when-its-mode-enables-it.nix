# SPDX-License-Identifier: MIT OR Apache-2.0
{
  with',
  renders,
  failsWith,
}:
failsWith "catalogued state for `web` but forbidden" (with' {
  nixmulti.services.web.state.archive.hostPath = "/example/archive/web";
})
&& renders (with' {
  nixmulti.services.web.storageMode = "archive";
  nixmulti.services.web.state.archive.hostPath = "/example/archive/web";
})
