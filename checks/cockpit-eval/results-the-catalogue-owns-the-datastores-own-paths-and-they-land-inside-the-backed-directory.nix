# SPDX-License-Identifier: MIT OR Apache-2.0
{ lib, goodCfg }:
lib.hasPrefix goodCfg.nixk3s.apps.example-portal.state.appdata.mountPath goodCfg.nixk3s.apps.example-portal.env.DB_URL
