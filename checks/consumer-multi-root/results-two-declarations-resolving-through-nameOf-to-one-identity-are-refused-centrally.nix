# SPDX-License-Identifier: MIT OR Apache-2.0
{ with', failsWith }:
failsWith "rendered name `frontend` is produced by more than one declaration" (with' {
  nixmulti.services.alias = {
    service = "web";
    version = "1.0.0";
    credentials.admin = {
      secret = "example-alias-credentials";
      key = "token";
    };
    state.data.hostPath = "/example/state/alias";
  };
})
