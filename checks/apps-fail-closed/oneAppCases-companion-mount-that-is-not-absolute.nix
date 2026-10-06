# SPDX-License-Identifier: MIT OR Apache-2.0
{ goodApp, companionImage }:
goodApp
// {
  state.data = {
    claim = "example-data";
    mountPath = "/data";
  };
  companions.web = {
    image = companionImage;
    mounts.data = [ { mountPath = "data"; } ];
  };
}
