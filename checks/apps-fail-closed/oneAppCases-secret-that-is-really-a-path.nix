# SPDX-License-Identifier: MIT OR Apache-2.0
{ goodApp }:
goodApp
// {
  secrets.creds = {
    secret = "/example/secrets/app.env";
    envFrom = true;
  };
}
