# SPDX-License-Identifier: MIT OR Apache-2.0
{ with', failsWith }:
failsWith "appears in more than one root" (with' {
  nixmulti.workers.web = {
    worker = "agent";
    version = "2.0.0";
  };
})
