# SPDX-License-Identifier: MIT OR Apache-2.0
{ goodApp }:
goodApp
// {
  secrets.creds = {
    secret = "example-app-credentials";
    mountPath = "run/creds";
  };
}

# One variable, two sources: whichever wins, it is not what was meant.
