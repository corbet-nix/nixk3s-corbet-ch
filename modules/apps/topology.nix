# SPDX-License-Identifier: MIT OR Apache-2.0
{
  cfg,
  platform,
  volumesOf,
  lib,
}:
let
  enabledApps = lib.filterAttrs (_: app: app.enable) cfg;

  # Which wake front fronts a scaled-to-zero app. `null` for an always-on app:
  # there is nothing to wake, and the label is then absent rather than lying.
  wakeFrontOf =
    app:
    if app.scaling != "scale-to-zero" then
      null
    else if app.wake != null then
      app.wake
    else if app.gpu then
      "sablier"
    else
      "keda";

  stateEntries = app: lib.attrValues app.state;
  secretEntries = app: lib.attrValues app.secrets;

  # DURABLE means the data outlives the pod, which is the property that decides
  # both the rollout strategy and the node pin. A ConfigMap, a Secret and a
  # scratch directory are none of those things.
  durable = st: st.claim != null || st.hostPath != null;

  backingCount =
    st:
    lib.count (b: b) [
      (st.claim != null)
      (st.hostPath != null)
      (st.configMap != null)
      (st.secret != null)
      st.emptyDir
    ];

  # Durable state is the usual reason an app cannot run two live copies, but it
  # is a PROXY. `singleWriter` is the property said directly.
  recreates = app: app.singleWriter || lib.any durable (stateEntries app);

  identityOf =
    app:
    if app.identity == null || app.identity == "root" then
      null
    else
      platform.identities.${app.identity} or null;

  usesEnvIdentity = app: app.identityEnv.user != null || app.identityEnv.group != null;

  wantsFsGroup = app: lib.any (st: st.ownership == "kubelet") (stateEntries app);

  # Volumes carrying a `hostPathType` that no backing of theirs will ever read.
  # `volumesOf` reads the field only on the hostPath side of an `if`, so on a
  # claim-backed volume the value was discarded before anything forced it — and
  # an option nothing forces is an option whose type is never checked. The
  # predicate therefore reads it as its FIRST term, which forces it on both
  # sides of that `if` rather than leaning on the render for one of them.
  strayHostPathTypes =
    app:
    lib.attrNames (
      lib.filterAttrs (_: st: st.hostPathType != "Directory" && st.hostPath == null) app.state
    );

  # hostPath-backed state pins the pod to whichever node holds that path. On a
  # one-node cluster that is invisible; the day a second node joins it becomes
  # "the app runs, and silently reads a different (or empty) directory".
  nodePinned = app: lib.any (st: st.hostPath != null) (stateEntries app);

  # The selector is name-only and MUST stay that way: a Deployment's selector
  # is immutable after creation, so folding a mutable classification like
  # `exposure` into it would make changing that class a delete-and-recreate.
  # Nothing about multi-container apps reaches this function, and that is
  # structural rather than disciplined: a companion is a pod-template change.
  selectorOf = app: { "app.kubernetes.io/name" = app.name; };

  labelsOf =
    app:
    let
      front = wakeFrontOf app;
    in
    selectorOf app
    // {
      "app.kubernetes.io/managed-by" = "nixk3s";
      "${platform.labelPrefix}/exposure" = app.exposure;
      "${platform.labelPrefix}/scaling" = app.scaling;
    }
    // lib.optionalAttrs (front != null) { "${platform.labelPrefix}/wake" = front; }
    // lib.optionalAttrs app.gpu { "${platform.labelPrefix}/gpu" = "true"; }
    // lib.optionalAttrs (nodePinned app) { "${platform.labelPrefix}/node-pinned" = "true"; }
    // lib.optionalAttrs (app.identity == "root") { "${platform.labelPrefix}/runs-as-root" = "true"; };

  gpuLimits =
    app:
    lib.optionalAttrs (app.gpu && platform.gpuResourceName != null) {
      ${platform.gpuResourceName} = 1;
    };

  # Namespaces this render CREATES, and who creates them. Two Applications both
  # creating one Namespace is two Argo owners for one object; caught below.
  creatorsOf =
    namespace:
    map (app: app.name) (
      lib.attrValues (
        lib.filterAttrs (_: app: app.createNamespace && app.namespace == namespace) enabledApps
      )
    );

  ## ---------------------------------------------------------------------
  ## Derived facts about the POD, now that it may hold more than one container
  ## ---------------------------------------------------------------------

  # Every container that is NOT the app's own. Both kinds share a shape, so
  # everything that is true of a container regardless of when it runs is
  # computed over this one list.
  otherContainers = app: lib.attrValues app.companions ++ app.init;

  containerNames = app: [ app.name ] ++ lib.attrNames app.companions ++ map (c: c.name) app.init;

  # Every port any ordinary container of this pod declares. Init containers are
  # excluded structurally: they have no `ports` term at all.
  podPorts = app: app.ports // lib.concatMapAttrs (_: c: c.ports) app.companions;

  # Names claimed twice. `podPorts` MERGES, so a collision would silently
  # resolve to whichever container sorted last — which is why this is computed
  # from the un-merged names and not from `podPorts`.
  duplicatePortNames =
    app:
    let
      all =
        lib.attrNames app.ports ++ lib.concatMap (c: lib.attrNames c.ports) (lib.attrValues app.companions);
    in
    lib.unique (lib.filter (n: lib.count (m: m == n) all > 1) all);

  publishedPorts = app: lib.filterAttrs (_: p: p.publish) (podPorts app);

  # Every port of the pod UN-MERGED, paired with where it was declared, so a
  # guard can name the field rather than the app — and so that a name claimed
  # twice does not hide one of them from the guard that is looking for it.
  podPortEntries =
    app:
    lib.mapAttrsToList (pname: p: {
      where = "ports.${pname}";
      inherit p;
    }) app.ports
    ++ lib.concatLists (
      lib.mapAttrsToList (
        cn: c:
        lib.mapAttrsToList (pname: p: {
          where = "companions.${cn}.ports.${pname}";
          inherit p;
        }) c.ports
      ) app.companions
    );

  # `null` means the app's own container — which is every app that has one, so
  # the term is invisible until a pod grows a second process.
  secretConsumers = app: sec: if sec.containers == null then [ app.name ] else sec.containers;

  # Volumes this app RENDERS, which is what a companion's `mounts` may name:
  # the `state` keys, plus the derived name of every Secret mounted as files.
  secretVolumeNames =
    app:
    map (n: "secret-${n}") (
      lib.attrNames (lib.filterAttrs (_: sec: sec.mountPath != null) app.secrets)
    );

  declaredVolumes = app: lib.attrNames app.state ++ secretVolumeNames app;

  # A Secret volume has no `state` entry to carry a `readOnly`; the mount's own
  # says everything there is to say about it.
  volumeReadOnlyOf = app: vname: app.state.${vname}.readOnly or false;

  unmountedVolumes =
    app:
    lib.attrNames (
      lib.filterAttrs (
        vname: st:
        st.mountPath == null
        && st.mounts == [ ]
        && !(lib.any (c: c.mounts ? ${vname}) (otherContainers app))
      ) app.state
    );

  ## ---------------------------------------------------------------------
  ## Types
  ## ---------------------------------------------------------------------

in
{
  inherit
    enabledApps
    wakeFrontOf
    stateEntries
    secretEntries
    durable
    backingCount
    recreates
    identityOf
    usesEnvIdentity
    wantsFsGroup
    strayHostPathTypes
    nodePinned
    selectorOf
    labelsOf
    gpuLimits
    creatorsOf
    otherContainers
    containerNames
    duplicatePortNames
    publishedPorts
    podPortEntries
    secretConsumers
    declaredVolumes
    volumeReadOnlyOf
    unmountedVolumes
    ;
}
