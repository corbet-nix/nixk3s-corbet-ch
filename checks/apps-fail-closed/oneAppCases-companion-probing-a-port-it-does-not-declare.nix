# SPDX-License-Identifier: MIT OR Apache-2.0
{ companionImage, goodMulti }:
goodMulti
// {
  companions.web = {
    image = companionImage;
    ports.front.number = 8081;
    probes.readiness.port = "http";
  };
}
