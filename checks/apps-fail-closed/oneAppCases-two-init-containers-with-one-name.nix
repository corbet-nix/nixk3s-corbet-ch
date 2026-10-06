# SPDX-License-Identifier: MIT OR Apache-2.0
{ goodApp, companionImage }:
goodApp
// {
  init = [
    {
      name = "example-step";
      image = companionImage;
    }
    {
      name = "example-step";
      image = companionImage;
    }
  ];
}

# A port name is the POD's, not the container's: `targetPort` by name would
# reach whichever container the attribute sort put last.
