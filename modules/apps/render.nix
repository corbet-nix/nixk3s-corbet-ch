# SPDX-License-Identifier: MIT OR Apache-2.0
{
  platform,
  secretEntries,
  recreates,
  identityOf,
  usesEnvIdentity,
  wantsFsGroup,
  nodePinned,
  selectorOf,
  labelsOf,
  gpuLimits,
  publishedPorts,
  secretConsumers,
  volumeReadOnlyOf,
  lib,
}:
let
  secretKeyEnv =
    app: cname:
    lib.concatMapAttrs (
      _: sec:
      lib.optionalAttrs (lib.elem cname (secretConsumers app sec)) (
        lib.mapAttrs (_: key: {
          valueFrom.secretKeyRef = {
            name = sec.secret;
            inherit key;
          }
          // lib.optionalAttrs sec.optional { optional = true; };
        }) sec.env
      )
    ) app.secrets;

  identityEnvOf =
    app:
    let
      id = identityOf app;
    in
    lib.optionalAttrs (id != null && app.identityEnv.user != null) {
      ${app.identityEnv.user} = {
        value = toString id.uid;
      };
    }
    // lib.optionalAttrs (id != null && app.identityEnv.group != null) {
      ${app.identityEnv.group} = {
        value = toString id.gid;
      };
    };

  containerEnv =
    app: cname:
    lib.mapAttrs (_: value: { inherit value; }) app.env // identityEnvOf app // secretKeyEnv app cname;

  envFromSources =
    app: cname:
    map (sec: {
      secretRef = {
        name = sec.secret;
      }
      // lib.optionalAttrs sec.optional { optional = true; };
    }) (lib.filter (sec: sec.envFrom && lib.elem cname (secretConsumers app sec)) (secretEntries app));

  podSecurityOf =
    app:
    let
      id = identityOf app;
      s = app.security;
    in
    lib.optionalAttrs (id != null && !(usesEnvIdentity app)) {
      runAsUser = id.uid;
      runAsGroup = id.gid;
    }
    # THE RULE, once: the kubelet recursively chowns an fsGroup volume on every
    # pod start, so it is rendered only where a volume ASKED for it.
    // lib.optionalAttrs (id != null && wantsFsGroup app) { inherit (id) fsGroup; }
    // lib.optionalAttrs (s.runAsNonRoot != null) { inherit (s) runAsNonRoot; }
    // lib.optionalAttrs (s.seccomp != null) { seccompProfile.type = s.seccomp; };

  # Takes the security attrset, not the app: every container in the pod has the
  # same three container-level fields and they mean the same thing on each.
  containerSecurityOf =
    s:
    lib.optionalAttrs (s.allowPrivilegeEscalation != null) { inherit (s) allowPrivilegeEscalation; }
    // lib.optionalAttrs (s.readOnlyRootFilesystem != null) { inherit (s) readOnlyRootFilesystem; }
    // lib.optionalAttrs (s.capabilitiesDrop != [ ]) { capabilities.drop = s.capabilitiesDrop; };

  # Takes the PORT SET, not the app: probe ports are container-local in
  # Kubernetes, and resolving them against the app was correct only while there
  # was one container.
  mkProbe =
    ports: probe:
    (
      if probe.path == null then
        { tcpSocket.port = ports.${probe.port}.number; }
      else
        {
          httpGet = {
            inherit (probe) path;
            port = ports.${probe.port}.number;
          };
        }
    )
    // {
      inherit (probe) periodSeconds failureThreshold timeoutSeconds;
    }
    // lib.optionalAttrs (probe.initialDelaySeconds > 0) {
      inherit (probe) initialDelaySeconds;
    };

  # A list ordered by key, so the rendered order is deterministic without this
  # module emitting any positional key of its own.
  itemsOf =
    st:
    lib.optionalAttrs (st.items != { }) {
      items = lib.mapAttrsToList (key: path: { inherit key path; }) st.items;
    };

  volumesOf =
    app:
    lib.mapAttrs (
      vname: st:
      {
        name = vname;
      }
      // (
        if st.claim != null then
          { persistentVolumeClaim.claimName = st.claim; }
        else if st.hostPath != null then
          {
            hostPath = {
              path = st.hostPath;
              type = st.hostPathType;
            };
          }
        else if st.configMap != null then
          {
            configMap = {
              name = st.configMap;
            }
            // itemsOf st;
          }
        else if st.secret != null then
          {
            secret = {
              secretName = st.secret;
            }
            // itemsOf st;
          }
        else
          { emptyDir = { }; }
      )
    ) app.state
    // lib.concatMapAttrs (
      sname: sec:
      lib.optionalAttrs (sec.mountPath != null) {
        "secret-${sname}" = {
          name = "secret-${sname}";
          secret = {
            secretName = sec.secret;
          }
          // lib.optionalAttrs sec.optional { optional = true; };
        };
      }
    ) app.secrets;

  # ONE keying rule for every mount in the pod. The KEY is what every private
  # overlay pins against, so it must NOT depend on which container is being
  # rendered: the first mount of a volume takes the volume's own name, the rest
  # take a zero-padded ordinal. `volumeMounts` merges on `mountPath` while this
  # grammar keys by VOLUME NAME, so a list definition would land under a second
  # key and mount the same path twice.
  mountAttrs =
    vname: volumeReadOnly: ms:
    lib.listToAttrs (
      lib.imap0 (
        i: m:
        lib.nameValuePair (if i == 0 then vname else "${vname}-${lib.fixedWidthNumber 2 i}") (
          {
            name = vname;
            inherit (m) mountPath;
          }
          // lib.optionalAttrs (m.subPath != null) { inherit (m) subPath; }
          // lib.optionalAttrs (volumeReadOnly || m.readOnly) { readOnly = true; }
        )
      ) ms
    );

  # The app's OWN container's view, read off `state` — where it has always
  # been. `mountPath` is the single-mount shorthand and reduces to a
  # one-element list.
  primaryMountsOf =
    app:
    lib.concatMapAttrs (
      vname: st:
      mountAttrs vname st.readOnly (
        if st.mounts != [ ] then
          st.mounts
        else
          lib.optional (st.mountPath != null) {
            mountPath = st.mountPath;
            subPath = null;
            readOnly = false;
          }
      )
    ) app.state
    // lib.concatMapAttrs (
      sname: sec:
      lib.optionalAttrs (sec.mountPath != null) {
        "secret-${sname}" = {
          name = "secret-${sname}";
          inherit (sec) mountPath;
          readOnly = true;
        };
      }
    ) app.secrets;

  otherMountsOf =
    app: c: lib.concatMapAttrs (vname: ms: mountAttrs vname (volumeReadOnlyOf app vname) ms) c.mounts;

  # Every container of the pod, paired with its own mount attrset — the shape
  # the per-container mount guards are computed over.
  containerMountViews =
    app:
    [
      {
        cname = app.name;
        mounts = primaryMountsOf app;
      }
    ]
    ++ lib.mapAttrsToList (cname: c: {
      inherit cname;
      mounts = otherMountsOf app c;
    }) app.companions
    ++ map (c: {
      cname = c.name;
      mounts = otherMountsOf app c;
    }) app.init;

  # Empty collections are left UNDEFINED rather than defined-and-empty: nixidy
  # drops a null field but renders `env: []`, and this spine's whole premise is
  # that a human reads and diffs the rendered tree.
  #
  # ONE renderer, three callers. It takes a normalized VIEW rather than the
  # app, and every field of the app's own view is the expression that was
  # inline before companions existed.
  mkContainer =
    view:
    {
      image = view.image;
    }
    // lib.optionalAttrs (view.env != { }) { env = view.env; }
    // lib.optionalAttrs (view.envFrom != [ ]) { envFrom = view.envFrom; }
    // lib.optionalAttrs (view.ports != { }) {
      ports = lib.mapAttrs (pname: port: {
        name = pname;
        containerPort = port.number;
        inherit (port) protocol;
      }) view.ports;
    }
    // lib.optionalAttrs (view.mounts != { }) { volumeMounts = view.mounts; }
    // lib.optionalAttrs (view.command != [ ]) { command = view.command; }
    // lib.optionalAttrs (view.args != [ ]) { args = view.args; }
    // lib.optionalAttrs (view.requests != { } || view.limits != { }) {
      resources =
        lib.optionalAttrs (view.requests != { }) { inherit (view) requests; }
        // lib.optionalAttrs (view.limits != { }) { inherit (view) limits; };
    }
    // lib.optionalAttrs (view.security != { }) { securityContext = view.security; }
    // lib.optionalAttrs (view.probes.readiness != null) {
      readinessProbe = mkProbe view.ports view.probes.readiness;
    }
    // lib.optionalAttrs (view.probes.liveness != null) {
      livenessProbe = mkProbe view.ports view.probes.liveness;
    }
    // lib.optionalAttrs (view.probes.startup != null) {
      startupProbe = mkProbe view.ports view.probes.startup;
    };

  noProbes = {
    readiness = null;
    liveness = null;
    startup = null;
  };

  primaryView = app: {
    inherit (app)
      image
      command
      args
      ports
      ;
    env = containerEnv app app.name;
    envFrom = envFromSources app app.name;
    mounts = primaryMountsOf app;
    # A device-plugin resource is integer-only and non-overcommittable, so the
    # request is stated alongside the limit rather than left to be inferred.
    requests = app.resources.requests // gpuLimits app;
    limits = app.resources.limits // gpuLimits app;
    security = containerSecurityOf app.security;
    probes = app.probes;
  };

  otherView = app: cname: c: {
    inherit (c) image command args;
    # An init container has no `ports` and no `probes` term at all.
    ports = c.ports or { };
    env = lib.mapAttrs (_: value: { inherit value; }) c.env // secretKeyEnv app cname;
    envFrom = envFromSources app cname;
    mounts = otherMountsOf app c;
    # Never `gpuLimits`: the device is the app's own container's.
    requests = c.resources.requests;
    limits = c.resources.limits;
    security = containerSecurityOf c.security;
    probes = c.probes or noProbes;
  };

  mkDeployment = app: {
    metadata.labels = labelsOf app;
    spec = {
      # Not rendered at all for a scale-to-zero app: see `scaling`.
      replicas = lib.mkIf (app.scaling == "always") app.replicas;
      strategy.type = if recreates app then "Recreate" else "RollingUpdate";
      selector.matchLabels = selectorOf app;
      template = {
        metadata.labels = labelsOf app;
        spec = {
          # The app's own container keeps the key `${app.name}` unconditionally
          # and forever: that key is what every private overlay writes against.
          containers = {
            ${app.name} = mkContainer (primaryView app);
          }
          // lib.mapAttrs (cname: c: mkContainer (otherView app cname c)) app.companions;
        }
        # A LIST, in WRITTEN order, because the kubelet runs init containers in
        # list order. The schema's list form keys each element by its `name` and
        # stamps the position, so the order is ours and the merge key stays the
        # container's plain name — which is what a private overlay writes
        # against. This module still writes no priority of its own and depends
        # on no attribute sort.
        #
        # It MUST stay behind `optionalAttrs`: nixidy drops a null field but
        # renders an empty list, so an unconditional definition would print
        # `initContainers: []` on every app that has none.
        // lib.optionalAttrs (app.init != [ ]) {
          initContainers = map (c: mkContainer (otherView app c.name c) // { inherit (c) name; }) app.init;
        }
        // lib.optionalAttrs (podSecurityOf app != { }) { securityContext = podSecurityOf app; }
        // lib.optionalAttrs (volumesOf app != { }) { volumes = volumesOf app; }
        # A hostPath-backed app can only run where the path is. Saying so
        # explicitly beats letting the scheduler find that out.
        // lib.optionalAttrs (nodePinned app && platform.hostPathNodeSelector != { }) {
          nodeSelector = platform.hostPathNodeSelector;
        };
      };
    };
  };

  mkService = app: {
    metadata.labels = labelsOf app;
    spec = {
      # ALWAYS ClusterIP. `exposure` is a class, and the front that implements
      # it lives outside the app — a Service type that carries an external
      # address would put a fleet number in a public app declaration.
      type = "ClusterIP";
      selector = selectorOf app;
      # `targetPort` is the port NAME, which Kubernetes resolves pod-wide —
      # which is exactly why a Service can target a companion's port with no
      # cross-reference and, decisively, with no change to `spec.selector`.
      ports = lib.mapAttrs (pname: port: {
        name = pname;
        port = if port.servicePort != null then port.servicePort else port.number;
        targetPort = pname;
        inherit (port) protocol;
      }) (publishedPorts app);
    };
  };

  mkNamespace = _app: {
    # LESSON 2, stamped explicitly rather than inherited: a namespace holding
    # live contents that Argo CD reads as no-longer-desired takes everything
    # inside it with it. No option turns this off.
    metadata.annotations."argocd.argoproj.io/sync-options" = "Prune=false";
    metadata.labels."app.kubernetes.io/managed-by" = "nixk3s";
  };

  ## ---------------------------------------------------------------------
  ## Guards
  ## ---------------------------------------------------------------------

in
{
  inherit
    secretKeyEnv
    volumesOf
    containerMountViews
    mkDeployment
    mkService
    mkNamespace
    ;
}
