# SPDX-License-Identifier: MIT OR Apache-2.0
{ with', failsWith }:
failsWith "unknown rendering kind `<lambda>`" (with' {
  nixmulti.services.broken-type.service = "invalid-type";
})
