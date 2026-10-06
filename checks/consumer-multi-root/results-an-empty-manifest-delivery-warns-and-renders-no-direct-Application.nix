# SPDX-License-Identifier: MIT OR Apache-2.0
{ with', warnsWith }:
warnsWith "manifest delivery with no manifests" (with' {
  nixmulti.services.elsewhere.service = "vendor";
})
