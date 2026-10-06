# SPDX-License-Identifier: MIT OR Apache-2.0
{ goodApp }:
goodApp
// {
  state.data = {
    claim = "example-data";
    mountPath = "/data";
  };
}

# A second container in the pod, with its own port, mount, probe and
# credential — every shape the cases above perturb, all of it legal here.
