# SPDX-License-Identifier: MIT OR Apache-2.0
{ goodCfg }:
goodCfg.nixk3s.apps.example-portal.identity == "root"
&& goodCfg.nixk3s.apps.example-portal.env.PUID == "4242"
&& goodCfg.nixk3s.apps.example-portal.env.PGID == "4242"
