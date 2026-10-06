# SPDX-License-Identifier: MIT OR Apache-2.0
{ goodApp }:
goodApp
// {
  identity = "example-role";
  state.cfg = {
    configMap = "example-config";
    mountPath = "/cfg";
    ownership = "kubelet";
  };
}
