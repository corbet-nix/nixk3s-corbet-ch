# SPDX-License-Identifier: MIT OR Apache-2.0
{ goodApp }:
goodApp
// {
  state.data = {
    claim = "example-data";
    mountPath = "/data";
    ownership = "kubelet";
  };
}

# This vocabulary only restricts, on every container in the pod.
