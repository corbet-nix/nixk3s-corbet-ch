# SPDX-License-Identifier: MIT OR Apache-2.0
{ goodApp }:
goodApp
// {
  state.cfg = {
    configMap = "example-config";
    mountPath = "/cfg";
    items."app.conf" = "/etc/app.conf";
  };
}
