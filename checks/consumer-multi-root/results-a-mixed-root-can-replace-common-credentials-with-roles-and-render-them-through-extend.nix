# SPDX-License-Identifier: MIT OR Apache-2.0
{ cfg, vendorManifests }:
cfg.nixk3s.apps.web.secrets.admin.secret == "example-web-credentials"
&& cfg.nixk3s.apps.web.secrets.admin.env.WEB_TOKEN == "token"
&& cfg.nixmulti.services.vendor.credentials.chartToken.key == "chart-token"
&& cfg.applications.vendor.yamls == vendorManifests
