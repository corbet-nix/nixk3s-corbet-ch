# SPDX-License-Identifier: MIT OR Apache-2.0
{ with', failsWith }:
failsWith "cannot stamp the grammar's prune protection" (with' {
  nixmulti.services.vendor.createNamespace = true;
})
