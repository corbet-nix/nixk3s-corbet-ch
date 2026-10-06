# SPDX-License-Identifier: MIT OR Apache-2.0
{ goodApp }:
goodApp
// {
  state.data = {
    claim = "example-data";
    mounts = [
      { mountPath = "/data"; }
      { mountPath = "/data-more"; }
    ];
  };
  state.data-01 = {
    claim = "example-data-01";
    mountPath = "/other";
  };
}

# `items` describes a projection only a keyed backing has.
