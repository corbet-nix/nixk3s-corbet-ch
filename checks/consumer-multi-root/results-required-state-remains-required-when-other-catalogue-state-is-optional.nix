# SPDX-License-Identifier: MIT OR Apache-2.0
{
  with',
  lib,
  failsWith,
}:
failsWith "marks required, and is missing `data`" (with' {
  nixmulti.services.web.state = lib.mkForce { };
})
