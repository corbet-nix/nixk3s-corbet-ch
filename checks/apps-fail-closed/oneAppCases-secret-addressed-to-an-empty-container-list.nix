# SPDX-License-Identifier: MIT OR Apache-2.0
{ goodApp }:
goodApp
// {
  secrets.creds = {
    secret = "example-app-credentials";
    env.EXAMPLE_TOKEN = "token";
    containers = [ ];
  };
}

# A variable defined twice on ONE container, where the app's own container
# is fine — the collision guard has to be per container to see this.
