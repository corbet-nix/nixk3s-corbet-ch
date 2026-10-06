# SPDX-License-Identifier: MIT OR Apache-2.0
{ lib, volumeCfg }:
volumeCfg.nixk3s.apps.two.state ? data
&& lib.attrNames volumeCfg.nixk3s.apps.two.state == [ "data" ]
&& volumeCfg.nixk3s.apps.two.state.data.hostPath == "/example/shared"
&&
  map (m: m.mountPath) volumeCfg.nixk3s.apps.two.state.data.mounts == [
    "/srv/app/userfiles"
    "/srv/app/plugins"
    "/srv/app/logs"
  ]
&&
  map (m: m.subPath) volumeCfg.nixk3s.apps.two.state.data.mounts == [
    "userfiles"
    "plugins"
    "logs"
  ]
&&
  volumeCfg.nixk3s.apps.two.companions.reader.mounts.data == [
    {
      mountPath = "/srv/reader/plugins";
      subPath = "plugins";
      readOnly = false;
    }
  ]
