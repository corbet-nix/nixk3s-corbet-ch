# SPDX-License-Identifier: MIT OR Apache-2.0
{ cfg, vendorManifests }:
cfg.nixmulti.renderedDirectly == [
  "vendor"
  "zz-nightly"
]
&& cfg.applications.vendor.syncPolicy.syncOptions.serverSideApply == "ServerSideApply=true"
&& cfg.applications.vendor.compareOptions.serverSideDiff == "ServerSideDiff=true"
&& cfg.applications.vendor.yamls == vendorManifests
&& cfg.applications.zz-nightly.syncPolicy.syncOptions.serverSideApply == "ServerSideApply=true"
