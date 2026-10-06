# SPDX-License-Identifier: MIT OR Apache-2.0
# Plain constructor arguments preserve the consumer module fixed point.
{
  platform,
  usesCommonOption,
  imageOf,
  renderedVolumeNameOf,
  joinSubPath,
  lib,
  catalogue,
  root,
  normalisePort,
  dropNulls,
}:
let
  securityOf =
    entry: w:
    let
      h = entry.hardening or null;
    in
    lib.optionalAttrs (w.harden && h != null) (
      lib.optionalAttrs ((h.capabilities or null) == "none") { capabilitiesDrop = [ "ALL" ]; }
      // lib.optionalAttrs ((h.privilegeEscalation or null) == "never") {
        allowPrivilegeEscalation = false;
      }
      // lib.optionalAttrs ((h.seccomp or null) != null) { seccomp = h.seccomp; }
      # ONLY THE RESTRICTION RENDERS. `read-only` is an established fact about the software and
      # becomes a field; `writable` and `unestablished` render nothing at all, for two different
      # reasons that land in the same place. `unestablished` means nobody has run this with a
      # read-only root and confirmed it works, and a class asserted without that is a guess wearing
      # a restriction's clothes. `writable` is established -- but `false` is already the platform's
      # default, so writing it out says nothing about the software and everything about what one
      # live container happens to carry, which is a cluster's history and belongs in a typed merge
      # where somebody types it on purpose.
      // lib.optionalAttrs ((h.rootFilesystem or null) == "read-only") {
        readOnlyRootFilesystem = true;
      }
      // lib.optionalAttrs ((h.runAsNonRoot or null) != null) { inherit (h) runAsNonRoot; }
    );

  # Four named scalars in, two maps out, nulls dropped. A field nobody set renders no key, which
  # is what lets a declaration carry exactly the subset its live object already has.
  resourcesOf = w: resourcesFrom w.resources;

  # WHICH VARIABLES carry credentials is the catalogue's; WHICH SECRET delivers them, and under
  # which keys, is the declaration's. Named keys rather than a wholesale `envFrom`: every variable
  # this software reads is already known by name, so a key added to the Secret later has no
  # business appearing in the process environment unannounced.
  #
  # Nothing here can carry a secret's CONTENT, which is what makes a declaration written against
  # this module safe to publish.
  # ONE Secret for every credential variable is the common case and the default. It is not the only
  # one: a workload can read one credential from a Secret somebody else owns and the rest from its
  # own, and a repository that could not say so would have to fork this option to say it. So a
  # per-variable override sits beside the default, the variables are GROUPED by whichever Secret
  # ends up delivering them, and the single-Secret case falls out as the group of size one.
  secretFor = w: v: w.credentials.secrets.${v} or w.credentials.secret;
  keyFor = w: v: w.credentials.keys.${v} or v;

  secretsOf =
    entry: w:
    let
      vars = entry.credentials or [ ];
      covered = lib.filter (v: secretFor w v != null) vars;
    in
    lib.mapAttrs (secretName: vs: {
      secret = secretName;
      env = lib.listToAttrs (map (v: lib.nameValuePair v (keyFor w v)) vs);
    }) (lib.groupBy (secretFor w) covered);

  # ── Other containers in the pod ──────────────────────────────────────────────────────────────
  #
  # A workload is not always one process. Two shapes exist and they are not interchangeable:
  #
  #   init        containers that run TO COMPLETION, IN ORDER, before the app's own starts.
  #               A list, because the order is the semantics -- an attrset would silently
  #               alphabetise any sequence that is not already alphabetical.
  #   companions  containers that run ALONGSIDE for the pod's life. An attrset, because their
  #               order is not a fact about anything.
  #
  # Both are CATALOGUE knowledge: which processes this software is, what each one runs, which of
  # the app's own directories each one sees. What a declaration owns is what it owns everywhere
  # else -- which build runs, and what it costs on this hardware.

  # THREE WAYS A CONTAINER GETS AN IMAGE, and the middle one is the common case people forget: a
  # process that ships inside the application's own installation has no image of its own.
  #   catalogue says null           -> the app's own image, and a declaration may not override it
  #   catalogue names a repository  -> the declaration MUST supply a whole reference
  # The fallback is deliberately the bare untagged repository: a total value, so the assertion
  # below has something to speak about, and unusable enough that nothing quietly runs on it.
  containerImageOf =
    entry: w: given: c:
    if (c.image or null) == null then
      imageOf entry w
    else if given != null then
      given
    else
      c.image;

  # Mounts are keyed by the CATALOGUE's name for a directory and must land on the volume this
  # DEPLOYMENT calls it. That coupling is easy to miss and fails loudly but late: a companion
  # mounting a volume the app no longer declares is refused by the grammar, not here.
  remapMounts =
    x@{ spec, w, ... }:
    ms:
    if usesCommonOption spec "state" then
      lib.foldl' (
        acc: key:
        let
          declared = w.state ? ${key};
          volume = if declared then renderedVolumeNameOf x key else key;
          prefix = if declared then w.state.${key}.subPath or null else null;
          mounts = map (m: m // { subPath = joinSubPath prefix (m.subPath or null); }) ms.${key};
        in
        acc // { ${volume} = (acc.${volume} or [ ]) ++ mounts; }
      ) { } (lib.attrNames ms)
    else
      ms;

  containerSecurityOf =
    entry: w: c:
    let
      h = c.hardening or null;
    in
    lib.optionalAttrs (w.harden && h != null) (
      lib.optionalAttrs ((h.capabilities or null) == "none") { capabilitiesDrop = [ "ALL" ]; }
      // lib.optionalAttrs ((h.privilegeEscalation or null) == "never") {
        allowPrivilegeEscalation = false;
      }
      // lib.optionalAttrs ((h.rootFilesystem or null) == "read-only") { readOnlyRootFilesystem = true; }
    );

  # A probe reads a socket through its OWN container's port table, which is the whole reason a
  # probe is not a property of the app.
  containerProbesOf =
    c:
    lib.optionalAttrs ((c.readiness or null) != null) {
      readiness = dropNulls ({ port = c.primaryPort; } // c.readiness);
    }
    // lib.optionalAttrs ((c.liveness or null) != null) {
      liveness = dropNulls ({ port = c.primaryPort; } // c.liveness);
    };

  companionsOf =
    x@{
      spec,
      entry,
      w,
      ...
    }:
    lib.mapAttrs (cname: c: {
      image = containerImageOf entry w (w.companionImages.${cname} or null) c;
      command = c.command or [ ];
      args = c.args or [ ];
      env = c.env or { };
      ports = lib.mapAttrs (_: normalisePort) (c.ports or { });
      mounts = remapMounts x (c.mounts or { });
      security = containerSecurityOf entry w c;
      probes = containerProbesOf c;
      # A companion nobody sized asks for nothing, which renders no `resources` block at all
      # rather than a zero -- a different and much worse claim.
      resources =
        if usesCommonOption spec "companionResources" then
          resourcesFrom (w.companionResources.${cname} or null)
        else
          resourcesFrom null;
    }) (entry.companions or { });

  initOf =
    x@{ entry, w, ... }:
    map (c: {
      inherit (c) name;
      image = containerImageOf entry w (w.initImages.${c.name} or null) c;
      command = c.command or [ ];
      args = c.args or [ ];
      env = c.env or { };
      mounts = remapMounts x (c.mounts or { });
      security = containerSecurityOf entry w c;
      # NO PORTS AND NO PROBES: the API server rejects a readiness probe on a non-restartable
      # init container, and a port on a process that has already exited is a fact about nothing.
    }) (entry.init or [ ]);

  resourcesFrom =
    r:
    if r == null then
      {
        requests = { };
        limits = { };
      }
    else
      {
        requests = dropNulls {
          cpu = r.cpuRequest;
          memory = r.memoryRequest;
        };
        limits = dropNulls {
          cpu = r.cpuLimit;
          memory = r.memoryLimit;
        };
      };

  # WHERE ANOTHER SERVICE IS. The catalogue names the VARIABLE this software reads an endpoint
  # from; the declaration says what the endpoint is. Neither half is the other's: which variable a
  # program looks in is a property of the program, and what answers on the other end is a property
  # of one cluster on one day.
  requiresEnvOf =
    entry: w:
    lib.mapAttrs' (key: r: lib.nameValuePair (entry.requires.${key}).env r.endpoint) w.requires;

  # ITS OWN PUBLIC URL, for the software that has to generate links to itself. Same split: the
  # catalogue names the variable, the declaration supplies the URL, and a catalogue that names no
  # such variable makes the declaration's `publicUrl` unreachable rather than silently ignored.
  selfEnvOf =
    entry: w:
    lib.optionalAttrs ((entry.selfUrlEnv or null) != null && w.publicUrl != null) {
      ${entry.selfUrlEnv} = w.publicUrl;
    };

  # WHO IT RUNS AS. A ROLE, never a number: the grammar resolves a role against the consumer's own
  # identity registry, so a uid typed here would be a second authority on it. The catalogue's part
  # is narrow and factual -- whether the image must START as root before dropping, and which
  # variable (if any) the software reads its own uid from.
  identityOf =
    entry: w:
    if (entry.identityEnv or null) != null && w.identity != null then
      {
        identity = w.identity;
        identityEnv = entry.identityEnv;
      }
    else if (entry.rootStart or false) then
      { identity = "root"; }
    else
      lib.optionalAttrs (w.identity != null) { identity = w.identity; };

  # ── The address test ─────────────────────────────────────────────────────────────────────────
  #
  # An endpoint names a SERVICE. An address is a fact about one network on one day, and a workload
  # handed one has been handed something that will be wrong later and wrong SILENTLY -- the
  # connection simply stops being answered. Refusing the literal is also what keeps a declaration
  # written against this module publishable.
in
{
  inherit
    securityOf
    resourcesOf
    secretFor
    secretsOf
    companionsOf
    initOf
    resourcesFrom
    requiresEnvOf
    selfEnvOf
    identityOf
    ;
}
