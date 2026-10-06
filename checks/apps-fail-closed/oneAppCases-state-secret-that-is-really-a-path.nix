# SPDX-License-Identifier: MIT OR Apache-2.0
{ goodApp }:
goodApp
// {
  state.cfg = {
    secret = "/example/secrets/app.env";
    mountPath = "/cfg";
  };
}

# `mountPath` is the single-mount shorthand for what `mounts` says at
# length; giving both is two answers to one question.
