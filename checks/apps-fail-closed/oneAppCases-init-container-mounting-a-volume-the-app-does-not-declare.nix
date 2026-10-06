# SPDX-License-Identifier: MIT OR Apache-2.0
{ goodApp, companionImage }:
goodApp
// {
  init = [
    {
      name = "example-step";
      image = companionImage;
      mounts.nowhere = [ { mountPath = "/srv"; } ];
    }
  ];
}
