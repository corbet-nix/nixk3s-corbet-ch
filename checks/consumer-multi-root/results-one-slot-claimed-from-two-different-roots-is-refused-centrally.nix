# SPDX-License-Identifier: MIT OR Apache-2.0
{ with', failsWith }:
failsWith "slot 70 is claimed by 2 workloads" (with' {
  nixmulti.tools.inspector = {
    tool = "inspector";
    slot = 70;
  };
})
