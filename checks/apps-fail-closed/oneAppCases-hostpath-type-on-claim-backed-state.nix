# SPDX-License-Identifier: MIT OR Apache-2.0
{ goodApp, renders }:
goodApp
// {
  state.data = {
    claim = "example-data";
    mountPath = "/data";
    hostPathType = "DirectoryOrCreate";
  };
}

# The same shape one level up: the Deployment renders `replicas` behind an
# `mkIf` on `scaling == "always"`, so a sleeping app's count is discarded
# before anything forces it, and any value at all used to render green.
