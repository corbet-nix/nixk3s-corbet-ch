# SPDX-License-Identifier: MIT OR Apache-2.0
{ cfg, vendorManifests }:
cfg.nixk3s.apps.web.name == "frontend"
&& cfg.nixk3s.apps.web.namespace == "example-control"
&& cfg.nixk3s.apps.web.project == "example"
&& cfg.nixk3s.apps.web.createNamespace
&& cfg.applications.vendor.namespace == "example-control"
&& cfg.applications.vendor.project == "example"
&& !cfg.applications.vendor.createNamespace
&& cfg.applications.vendor.yamls == vendorManifests
&& cfg.applications.vendor.syncPolicy.syncOptions.serverSideApply == "ServerSideApply=true"
&& cfg.applications.vendor.compareOptions.serverSideDiff == "ServerSideDiff=true"
