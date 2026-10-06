# SPDX-License-Identifier: MIT OR Apache-2.0
{ goodApp }:
goodApp
// {
  state.one = {
    claim = "example-one";
    mountPath = "/data";
  };
  state.two = {
    claim = "example-two";
    mountPath = "/data";
  };
}

# The second and later mounts of a volume take the key `<volume>-NN`, so a
# volume already named that silently loses one of them.
