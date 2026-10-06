# SPDX-License-Identifier: MIT OR Apache-2.0
{
  with',
  lib,
  failsWith,
}:
failsWith "missing required credential roles: admin" (with' {
  nixmulti.services.web.credentials = lib.mkForce { };
})
