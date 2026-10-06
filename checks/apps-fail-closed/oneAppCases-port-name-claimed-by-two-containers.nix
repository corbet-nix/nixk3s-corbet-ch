# SPDX-License-Identifier: MIT OR Apache-2.0
{ goodApp, companionImage }:
goodApp
// {
  companions.web = {
    image = companionImage;
    ports.http.number = 8081;
  };
}

# A volume is declared once, on the app. The kubelet would refuse the pod;
# this is the cheaper place to find out.
