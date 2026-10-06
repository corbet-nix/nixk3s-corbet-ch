# SPDX-License-Identifier: MIT OR Apache-2.0
{ goodApp }:
goodApp
// {
  identity = "example-role";
  identityEnv = {
    user = "EXAMPLE_UID";
    group = "EXAMPLE_GID";
  };
  singleWriter = true;
}

# The reserved sentinel: said out loud rather than left to be inferred.
