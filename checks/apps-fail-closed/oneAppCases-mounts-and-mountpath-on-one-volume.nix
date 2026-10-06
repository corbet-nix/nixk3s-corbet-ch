# SPDX-License-Identifier: MIT OR Apache-2.0
{ goodApp }:
goodApp
// {
  state.data = {
    claim = "example-data";
    mountPath = "/data";
    mounts = [ { mountPath = "/data-again"; } ];
  };
}

# Only reachable now that `mountPath` may be null: a volume nothing reads is
# a typo, not a declaration.
