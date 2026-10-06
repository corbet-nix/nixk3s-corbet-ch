# SPDX-License-Identifier: MIT OR Apache-2.0
{ lib }:
let
  emptyStartWarnings =
    x:
    let
      inherit (x) name s face;
    in
    lib.mapAttrsToList (key: backing: {
      when = backing.emptyStartAccepted != null;
      message =
        "nixk3s.cockpit: surface `${name}` starts against an EMPTY `${key}` rather than "
        + "refusing to: ${face.state.${key}.mustExistReason or ""}. Accepted here because: "
        + "${backing.emptyStartAccepted or ""}. That reason expires the day the object can be "
        + "rolled; `hostPathType = \"Directory\"` is the fix and this line is the reminder.";
    }) s.state;

  warnings =
    surfaces:
    lib.concatMap (
      x:
      let
        inherit (x) name s face;
      in
      emptyStartWarnings x
      ++ [
        {
          when = s.scaling == "scale-to-zero" && s.wake == null;
          message =
            "nixk3s.cockpit: surface `${name}` is declared scale-to-zero with no wake front, so "
            + "nothing brings it back. At zero replicas that is not an idle face, it is an "
            + "unreachable one -- and a cockpit you cannot open is worse than one that is merely "
            + "slow, because you reach for it exactly when something else is wrong.";
        }
        {
          when = s.exposure == "public" && face.authProviderEnv != null && !(s.env ? ${face.authProviderEnv});
          message =
            "nixk3s.cockpit: surface `${name}` is exposed to the internet and sets no "
            + "`${face.authProviderEnv}`, so nothing in this declaration says how it authenticates "
            + "anybody. This face is a map of the platform's own surfaces; whether an authenticating "
            + "front sits in front of it is something one deployment can see and this repository "
            + "cannot, which is why this warns rather than refuses.";
        }
      ]
    ) surfaces;

  ## ---------------------------------------------------------------------
  ## The declaration surface
  ## ---------------------------------------------------------------------

in
{
  inherit warnings;
}
