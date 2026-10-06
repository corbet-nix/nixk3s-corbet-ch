# SPDX-License-Identifier: MIT OR Apache-2.0
{ goodApp }:
goodApp
// {
  state.cfg = {
    configMap = "example-config";
    mountPath = "/cfg";
    items."app.conf" = "../app.conf";
  };
}

## -------------------------------------------------------------------
## Identity: a role here, numbers at the site, and nothing silently dropped
## -------------------------------------------------------------------
