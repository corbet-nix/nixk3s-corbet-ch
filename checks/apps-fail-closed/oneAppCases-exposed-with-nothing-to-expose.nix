# SPDX-License-Identifier: MIT OR Apache-2.0
{ goodApp }:
{
  namespace = "example-apps";
  image = goodApp.image;
  exposure = "public";
}
