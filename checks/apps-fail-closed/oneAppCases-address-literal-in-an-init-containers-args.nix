# SPDX-License-Identifier: MIT OR Apache-2.0
{ goodApp, companionImage }:
goodApp
// {
  init = [
    {
      name = "example-wait";
      image = companionImage;
      args = [ "--peer=10.0.0.7" ];
    }
  ];
}

# "Nothing to expose" now means nothing PUBLISHED, not "no ports".
