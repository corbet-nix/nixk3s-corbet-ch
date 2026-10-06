# SPDX-License-Identifier: MIT OR Apache-2.0
{ lib, goodCfg }:
lib.attrNames goodCfg.nixk3s.apps == [ "example-portal" ]
