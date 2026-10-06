# SPDX-License-Identifier: MIT OR Apache-2.0
{
  lib,
  catalogueVolumeNameOf,
  volumeRenders,
  volumeCfg,
}:
volumeRenders catalogueVolumeNameOf
&& volumeCfg.nixvolume.workloads.one.state ? legacyData
&& volumeCfg.nixvolume.workloads.one.state ? cacheData
&& !(volumeCfg.nixk3s.apps.one.state ? legacyData)
&& !(volumeCfg.nixk3s.apps.one.state ? cacheData)
&& volumeCfg.nixk3s.apps.one.state."legacy-data".hostPath == "/example/legacy/data"
&& volumeCfg.nixk3s.apps.one.state."cache-data".hostPath == "/example/legacy/cache"
&& builtins.hasAttr "cache-data" volumeCfg.nixk3s.apps.one.companions.reader.mounts
&& builtins.hasAttr "legacy-data" (lib.head volumeCfg.nixk3s.apps.one.init).mounts
