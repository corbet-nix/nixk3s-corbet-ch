# SPDX-License-Identifier: MIT OR Apache-2.0
{ goodApp, renders }:
goodApp
// {
  state.data = {
    claim = "example-data";
    mountPath = "/data";
    hostPathType = "NotAKubernetesType";
  };
}

# `mkDeployment` renders `replicas` behind an `mkIf` on `scaling`.
