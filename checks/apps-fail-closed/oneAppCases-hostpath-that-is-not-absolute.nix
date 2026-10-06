# SPDX-License-Identifier: MIT OR Apache-2.0
{ goodApp }:
goodApp
// {
  state.data = {
    hostPath = "example/data";
    mountPath = "/data";
  };
}

# A `hostPathType` on the backing that has no host path. `volumesOf` reads
# the field on the hostPath side of the backing choice and nowhere else, so
# this value used to be accepted, discarded, and — the part that matters —
# never type-checked. Both halves are cases here: the declaration that means
# nothing, and the one that is not even of the right type, because only the
# second proves the value is now FORCED rather than merely compared.
