# SPDX-License-Identifier: MIT OR Apache-2.0
{ goodApp, companionImage }:
goodApp
// {
  companions.web = {
    image = companionImage;
    env.EXAMPLE_TOKEN = "plain";
  };
  secrets.creds = {
    secret = "example-app-credentials";
    env.EXAMPLE_TOKEN = "token";
    containers = [ "web" ];
  };
}

# A probe reads a socket through its OWN container's port table. Both
# directions, because a pod-wide check would accept both.
