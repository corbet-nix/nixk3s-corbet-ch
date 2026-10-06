# SPDX-License-Identifier: MIT OR Apache-2.0
{ goodApp }:
goodApp
// {
  identity = "example-role";
  identityEnv.user = "EXAMPLE_UID";
  env.EXAMPLE_UID = "1000";
}
