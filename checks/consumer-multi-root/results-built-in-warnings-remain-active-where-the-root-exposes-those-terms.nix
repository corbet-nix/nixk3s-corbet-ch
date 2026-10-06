# SPDX-License-Identifier: MIT OR Apache-2.0
{
  with',
  base,
  warnsWith,
}:
warnsWith "workload `web` asks for no CPU or memory" base
&& warnsWith "workload `web` is declared scale-to-zero with no wake front" (with' {
  nixmulti.services.web.scaling = "scale-to-zero";
})
