# SPDX-License-Identifier: MIT OR Apache-2.0
{ goodApp, companionImage }:
goodApp
// {
  companions.web = {
    image = companionImage;
    mounts.nowhere = [ { mountPath = "/srv"; } ];
  };
}
