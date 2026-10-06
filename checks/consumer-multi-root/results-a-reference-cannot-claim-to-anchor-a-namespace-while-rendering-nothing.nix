# SPDX-License-Identifier: MIT OR Apache-2.0
{
  with',
  renders,
  failsWith,
}:
failsWith "a reference renders no object at all" (with' {
  nixmulti.services.external.createNamespace = true;
})
