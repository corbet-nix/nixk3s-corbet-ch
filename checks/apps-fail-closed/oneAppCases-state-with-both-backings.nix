# SPDX-License-Identifier: MIT OR Apache-2.0
{ goodApp }:
goodApp
// {
  state.data = {
    claim = "example-data";
    hostPath = "/example/data";
    mountPath = "/data";
  };
}
