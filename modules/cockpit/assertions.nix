# SPDX-License-Identifier: MIT OR Apache-2.0
{
  catalogue,
  addressingComposed,
  reservedEnvOf,
  secretEnvNamesOf,
  lib,
  options,
}:
let
  stateAssertions =
    surfaces:
    lib.concatMap (
      x:
      let
        inherit (x) name s face;
      in
      # THE MUST-EXIST GUARD, quoting the catalogue's own reason back rather than restating it. A
      # backing that creates the directory when it is missing does not turn a lost volume into a
      # failed start; it turns it into a healthy pod with nothing in it.
      lib.mapAttrsToList (key: backing: {
        assertion =
          !(face.state ? ${key})
          || !(face.state.${key}.mustExist or false)
          || backing.hostPath == null
          || backing.hostPathType == "Directory"
          || backing.emptyStartAccepted != null;
        message =
          "nixk3s.cockpit: surface `${name}` backs `${key}` with a node path that is CREATED when "
          + "missing (`hostPathType = \"${backing.hostPathType}\"`), and the catalogue says that "
          + "directory must already hold data: ${face.state.${key}.mustExistReason or ""}. Back it "
          + "with `\"Directory\"`, which refuses to start the pod instead -- or, if the LIVE object "
          + "already carries the creating backing and moving it is a rollout this change is not "
          + "allowed to make, say why in `emptyStartAccepted` and the exception becomes a warning "
          + "and a countable entry instead of a paragraph in a commit message.";
      }) s.state

      # AND THE TWO GUARDS THAT KEEP THAT WAIVER FROM BECOMING A SETTING. The first reads the value
      # as its own first term, on every path, so the option is type-checked for a declaration that
      # never uses it; the second is the only thing that stops "accepted" from being the shortest
      # way past a refusal somebody found inconvenient.
      ++ lib.mapAttrsToList (key: backing: {
        assertion =
          backing.emptyStartAccepted == null
          || (
            (face.state.${key}.mustExist or false)
            && backing.hostPath != null
            && backing.hostPathType == "DirectoryOrCreate"
          );
        message =
          "nixk3s.cockpit: surface `${name}` accepts an empty start for `${key}` and nothing here "
          + "refuses one -- either the catalogue does not say that directory must already hold "
          + "data, or the backing already refuses to create it. An acknowledgement of a risk "
          + "nobody is taking outlives the risk and then reads as permission: delete it.";
      }) s.state
      ++ lib.mapAttrsToList (key: backing: {
        assertion = backing.emptyStartAccepted == null || s.adopt;
        message =
          "nixk3s.cockpit: surface `${name}` accepts an empty start for `${key}` and is not "
          + "adopting anything (`adopt = false`). The one thing that acceptance can honestly mean "
          + "is that a LIVE object already carries the creating backing and changing it is a "
          + "manifest change -- which on a face whose database forces `Recreate` is a "
          + "stop-then-start, not a rolling update. On an object nobody has created yet there is "
          + "nothing to accept: write `\"Directory\"` and the pod refuses to start against "
          + "nothing.";
      }) s.state
    ) surfaces;

  # ── PROBES: the catalogue names them, the declaration budgets them ────────────────────────────
  probeAssertions =
    surfaces:
    lib.concatMap (
      x:
      let
        inherit (x) name s face;
        refused = lib.attrNames (face.probesRefused or { });
        needed = lib.attrNames face.probes;
        budgeted = lib.attrNames (removeAttrs s.probes refused);
      in
      [
        {
          assertion = budgeted == needed;
          message =
            "nixk3s.cockpit: surface `${name}` must budget every probe the catalogue says this face "
            + "needs, and budgets "
            + (if budgeted == [ ] then "none" else lib.concatMapStringsSep ", " (k: "`${k}`") budgeted)
            + ". It needs: "
            + (
              if needed == [ ] then
                "none"
              else
                lib.concatStringsSep ", " (lib.mapAttrsToList (k: v: "`${k}` on ${v.path}") face.probes)
            )
            + ". The catalogue knows WHICH probes there are and WHAT answers them; how long each may "
            + "take is a measurement of one cluster's disks, so the numbers are this declaration's "
            + "and are defaulted nowhere.";
        }
      ]
      ++ map (probe: {
        assertion = !(s.probes ? ${probe});
        message =
          "nixk3s.cockpit: surface `${name}` budgets a `${probe}` probe and the catalogue says "
          + "this face must not have one: ${face.probesRefused.${probe}}.";
      }) refused
    ) surfaces;

  envAssertions =
    surfaces:
    lib.concatMap (
      x:
      let
        inherit (x) name s face;
        reserved = reservedEnvOf face;
        taken = lib.filter (k: s.env ? ${k}) reserved;
        fromSecret = secretEnvNamesOf s;
        missingSecretEnv = lib.filter (k: !(lib.elem k fromSecret)) face.secretEnv;
        secretAsValue = lib.filter (k: s.env ? ${k}) face.secretEnv;
      in
      [
        {
          assertion = taken == [ ];
          message =
            "nixk3s.cockpit: surface `${name}` sets "
            + lib.concatMapStringsSep ", " (k: "`${k}`") taken
            + ", which the catalogue owns. Those variables describe the container's own insides -- "
            + "where its datastores live inside it, and the identity its entrypoint drops to -- so a "
            + "deployment that redefines one is pointing the software at something this pod is not.";
        }
        {
          assertion = missingSecretEnv == [ ];
          message =
            "nixk3s.cockpit: surface `${name}` must take "
            + lib.concatMapStringsSep ", " (k: "`${k}`") missingSecretEnv
            + " from a Secret, and takes it from nothing. A value that must survive every restart "
            + "unchanged cannot come from a tree that is rewritten on every render.";
        }
        {
          assertion = secretAsValue == [ ];
          message =
            "nixk3s.cockpit: surface `${name}` sets "
            + lib.concatMapStringsSep ", " (k: "`${k}`") secretAsValue
            + " as a plain value. That is a secret by reference or not at all: everything rendered "
            + "here is committed, so a value written there is a secret published.";
        }
      ]
    ) surfaces;

  identityAssertions =
    surfaces:
    lib.concatMap (
      x:
      let
        inherit (x) name s face;
      in
      [
        {
          assertion = face.dropsPrivilegesVia == null || s.posixIdentity != null;
          message =
            "nixk3s.cockpit: surface `${name}` runs an image that starts as root and DROPS to the "
            + "identity it is handed"
            + lib.optionalString (
              face.dropsPrivilegesVia != null
            ) " (`${face.dropsPrivilegesVia.user}`/`${face.dropsPrivilegesVia.group}`)"
            + ", and no `posixIdentity` says which one. The entrypoint chowns the backed directory "
            + "to that identity, so guessing it is guessing the ownership of somebody's storage.";
        }
        {
          assertion = face.dropsPrivilegesVia != null || s.posixIdentity == null;
          message =
            "nixk3s.cockpit: surface `${name}` states a `posixIdentity` and its image does not drop "
            + "privileges through one. Nothing would read those numbers, and an identity nothing "
            + "reads is a pod running as something else with a declaration saying otherwise.";
        }
      ]
    ) surfaces;

  addressingAssertions =
    surfaces:
    let
      claimed = lib.filter (x: x.s.slot != null) surfaces;
    in
    map (x: {
      assertion = addressingComposed;
      message =
        "nixk3s.cockpit: surface `${x.name}` claims slot ${toString x.s.slot} and the band model is "
        + "not part of this render, so `origin` and `slot` are not options any module here defines. "
        + "Compose `nixidyModules.addressing` (or `nixidyModules.default`) alongside this module, or "
        + "drop the slot: a position nothing governs is a number, not an identity.";
    }) claimed;

  ## ---------------------------------------------------------------------
  ## Warnings — `{ when; message; }`, so the condition travels with the text
  ## and the renderer decides whether to print it.
  ## ---------------------------------------------------------------------

  # ACCEPTED, NOT SILENT. The refusal in `stateAssertions` is waived by a declaration that says
  # why, and this is what the waiver costs: a sentence at every render naming the directory, the
  # risk in the catalogue's own words, and the reason it is being taken anyway. A warning nobody
  # can turn off is the honest price of an exception only a live object can justify.
in
{
  inherit
    stateAssertions
    probeAssertions
    envAssertions
    identityAssertions
    addressingAssertions
    ;
}
