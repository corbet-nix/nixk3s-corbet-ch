# SPDX-License-Identifier: MIT OR Apache-2.0
{ goodApp }:
goodApp
// {
  env.EXAMPLE_TOKEN = "plain";
  secrets.creds.env.EXAMPLE_TOKEN = "token";
}

# Guards against rendering something that cannot work.
