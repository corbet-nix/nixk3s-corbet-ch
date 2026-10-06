# SPDX-License-Identifier: MIT OR Apache-2.0
{ goodApp }:
goodApp
// {
  state.cfg = {
    configMap = "example-config";
    mountPath = "/cfg";
    items."app.conf" = 12345;
  };
}

# `mkService` is the only reader of `servicePort`, and it now sits behind
# `rendersService` — so on an app that publishes nothing it is never read.
