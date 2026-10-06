# SPDX-License-Identifier: MIT OR Apache-2.0
{ goodApp }:
goodApp
// {
  ports.http = {
    number = 8080;
    publish = false;
    servicePort = "eighty";
  };
}
