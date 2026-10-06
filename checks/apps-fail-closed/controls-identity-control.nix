# SPDX-License-Identifier: MIT OR Apache-2.0
{ goodApp }:
goodApp
// {
  identity = "example-role";
  security = {
    runAsNonRoot = true;
    seccomp = "RuntimeDefault";
    allowPrivilegeEscalation = false;
    readOnlyRootFilesystem = false;
    capabilitiesDrop = [ "ALL" ];
  };
  state.data = {
    claim = "example-data";
    mountPath = "/data";
    ownership = "kubelet";
  };
}
