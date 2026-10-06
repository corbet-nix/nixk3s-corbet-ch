# SPDX-License-Identifier: MIT OR Apache-2.0
{
  otherContainers,
  containerNames,
  declaredVolumes,
  secretKeyEnv,
  lib,
}:
let
  relativeAndClean = p: !(lib.hasPrefix "/" p) && !(lib.hasInfix ".." p);

  # Mounts of one container that land on the same path. `volumeMounts` merges
  # on `mountPath`, so one of them is invisible and which one depends on the
  # emission order.
  duplicateMountPaths =
    ms:
    let
      ps = map (m: m.mountPath) (lib.attrValues ms);
    in
    lib.unique (lib.filter (p: lib.count (q: q == p) ps > 1) ps);

  # A mount whose path lies UNDER another mount's path, emitted BEFORE it: the
  # later, shallower mount covers the earlier one and its contents are
  # invisible to the process. Emission order is the attribute sort, which is
  # what `lib.attrValues` reproduces.
  shadowedMounts =
    ms:
    let
      ps = map (m: m.mountPath) (lib.attrValues ms);
    in
    lib.concatLists (
      lib.imap0 (
        i: child:
        lib.concatLists (
          lib.imap0 (
            j: parent:
            lib.optional (
              j > i && parent != child && lib.hasPrefix "${parent}/" child
            ) "`${child}` under `${parent}`"
          ) ps
        )
      ) ps
    );

  # State keys whose ordinal form would collide with another key: a volume
  # named `data` with three mounts mints `data-01` and `data-02`, so a
  # second volume literally named `data-01` silently loses one of them.
  collidingStateKeys =
    app:
    let
      names = lib.attrNames app.state;
    in
    lib.filter (n: lib.any (m: builtins.match "${n}-[0-9][0-9]" m != null) names) names;

  # Container-level `security` of every container in the pod, named, so a
  # violation can say which container carries it.
  containerSecurities =
    app:
    [
      {
        cname = app.name;
        inherit (app) security;
      }
    ]
    ++ lib.mapAttrsToList (cname: c: {
      inherit cname;
      inherit (c) security;
    }) app.companions
    ++ map (c: {
      cname = c.name;
      inherit (c) security;
    }) app.init;

  # Every mount record any non-primary container declares, flattened, for the
  # path guards. The app's own mounts are guarded through `state` itself.
  otherMountRecords =
    app: lib.concatLists (map (c: lib.concatLists (lib.attrValues c.mounts)) (otherContainers app));

  # Volume names a companion or init container mounts that this app does not
  # render at all.
  undeclaredMountKeys =
    app:
    let
      declared = declaredVolumes app;
    in
    lib.unique (
      lib.concatMap (c: lib.filter (v: !(lib.elem v declared)) (lib.attrNames c.mounts)) (
        otherContainers app
      )
    );

  # Secret consumers naming a container the app does not declare.
  unknownSecretConsumers =
    app:
    let
      known = containerNames app;
    in
    lib.unique (
      lib.concatLists (
        lib.mapAttrsToList (
          _: sec: lib.filter (c: !(lib.elem c known)) (if sec.containers == null then [ ] else sec.containers)
        ) app.secrets
      )
    );

  # Probes naming a port their OWN container does not declare.
  strayProbePorts =
    app:
    let
      check =
        prefix: ports: probes:
        lib.filter (x: x != null) (
          lib.mapAttrsToList (
            pn: probe: if probe != null && !(ports ? ${probe.port}) then "${prefix}${pn}" else null
          ) probes
        );
    in
    check "probes." app.ports app.probes
    ++ lib.concatLists (
      lib.mapAttrsToList (cn: c: check "companions.${cn}.probes." c.ports c.probes) app.companions
    );

  # One variable defined twice on one container: whichever wins, it is not what
  # was meant.
  envCollisions =
    app:
    let
      collide =
        cname: plain: lib.intersectLists (lib.attrNames plain) (lib.attrNames (secretKeyEnv app cname));
    in
    collide app.name app.env
    ++ lib.concatLists (lib.mapAttrsToList (cn: c: collide cn c.env) app.companions)
    ++ lib.concatLists (map (c: collide c.name c.env) app.init);

  identityEnvNames =
    app:
    lib.filter (n: n != null) [
      app.identityEnv.user
      app.identityEnv.group
    ];

in
{
  inherit
    relativeAndClean
    duplicateMountPaths
    shadowedMounts
    collidingStateKeys
    containerSecurities
    otherMountRecords
    undeclaredMountKeys
    unknownSecretConsumers
    strayProbePorts
    envCollisions
    identityEnvNames
    ;
}
