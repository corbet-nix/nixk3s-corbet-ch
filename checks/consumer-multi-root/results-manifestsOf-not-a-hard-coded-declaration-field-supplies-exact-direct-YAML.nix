# SPDX-License-Identifier: MIT OR Apache-2.0
{ cfg, vendorManifests }:
cfg.nixmulti.services.vendor.manifests == [ ]
&& cfg.nixmulti.services.vendor.generatedManifests == vendorManifests
&& cfg.applications.vendor.yamls == vendorManifests
