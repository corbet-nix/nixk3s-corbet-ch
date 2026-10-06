# SPDX-License-Identifier: MIT OR Apache-2.0
{ goodCfg }:
goodCfg.nixk3s.apps.example-portal.secrets.example-portal-secrets.env.SECRET_ENCRYPTION_KEY
== "encryption-key"
