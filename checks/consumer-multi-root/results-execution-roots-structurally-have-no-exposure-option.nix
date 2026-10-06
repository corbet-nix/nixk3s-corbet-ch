# SPDX-License-Identifier: MIT OR Apache-2.0
{ with', renders }:
!renders (with' {
  nixmulti.workers.agent.exposure = "internal";
})
