# SPDX-License-Identifier: MIT OR Apache-2.0
{ with', failsWith }:
failsWith "unknown rendering kind `misspelt`" (with' {
  nixmulti.services.broken.service = "invalid";
})
