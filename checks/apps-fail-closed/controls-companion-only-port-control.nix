# SPDX-License-Identifier: MIT OR Apache-2.0
{ goodApp, companionImage }:
{
  namespace = "example-apps";
  image = goodApp.image;
  exposure = "public";
  companions.web = {
    image = companionImage;
    ports.http = {
      number = 8080;
      servicePort = 80;
    };
  };
}
