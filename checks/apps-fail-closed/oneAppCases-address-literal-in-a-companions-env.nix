# SPDX-License-Identifier: MIT OR Apache-2.0
{ goodApp, companionImage }:
goodApp
// {
  companions.web = {
    image = companionImage;
    env.EXAMPLE_PEER = "10.0.0.7";
  };
}
