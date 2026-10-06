# SPDX-License-Identifier: MIT OR Apache-2.0
{ goodApp }:
goodApp
// {
  state.data = {
    hostPath = "/example/data";
    mountPath = "/data";
    items."app.conf" = "app.conf";
  };
}
