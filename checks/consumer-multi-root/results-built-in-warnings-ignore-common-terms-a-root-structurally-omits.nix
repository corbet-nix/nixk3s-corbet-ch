# SPDX-License-Identifier: MIT OR Apache-2.0
{
  with',
  base,
  warnsWith,
}:
!warnsWith "workload `agent` asks for no CPU or memory" base
&& !warnsWith "workload `agent` is declared scale-to-zero with no wake front" (with' {
  nixmulti.workers.agent.scaling = "scale-to-zero";
})
