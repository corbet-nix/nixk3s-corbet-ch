# SPDX-License-Identifier: MIT OR Apache-2.0
{ goodApp }:
goodApp
// {
  state.cfg = {
    configMap = "example-config";
    emptyDir = true;
    mountPath = "/cfg";
  };
}

# Two more name fields, the same rule: a name is not a path.
