# SPDX-License-Identifier: MIT OR Apache-2.0
{ goodApp }:
goodApp
// {
  state.data = {
    claim = "example-data";
    mounts = [
      {
        mountPath = "/data";
        subPath = "../etc";
      }
    ];
  };
}

# `volumeMounts` merges on the path, so one of these is invisible and which
# one depends on emission order.
