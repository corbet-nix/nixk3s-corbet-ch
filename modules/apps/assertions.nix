# SPDX-License-Identifier: MIT OR Apache-2.0
{
  platform,
  tenancy,
  tenancyActive,
  builtinProject,
  addressLiterals,
  offendingStrings,
  wakeFrontOf,
  stateEntries,
  secretEntries,
  durable,
  backingCount,
  identityOf,
  usesEnvIdentity,
  strayHostPathTypes,
  creatorsOf,
  containerNames,
  duplicatePortNames,
  publishedPorts,
  podPortEntries,
  unmountedVolumes,
  secretKeyEnv,
  volumesOf,
  containerMountViews,
  mkDeployment,
  mkService,
  relativeAndClean,
  duplicateMountPaths,
  collidingStateKeys,
  containerSecurities,
  otherMountRecords,
  undeclaredMountKeys,
  unknownSecretConsumers,
  strayProbePorts,
  envCollisions,
  identityEnvNames,
  lib,
}:
let
  mkAssertions = app: [
    {
      assertion = !tenancyActive || app.project == builtinProject || (tenancy.projects ? ${app.project});
      message =
        "app `${app.name}` targets AppProject `${app.project}`, which the tenancy model does not define. "
        + "Add it to `nixk3s.tenancy.projects`, or point the app at a project that exists.";
    }
    {
      # LESSON 1. Not a warning: an Application outside its project's
      # destinations does not sync PARTIALLY, it refuses to sync at all.
      assertion =
        !tenancyActive
        || app.project == builtinProject
        || !(tenancy.projects ? ${app.project})
        || lib.elem app.namespace tenancy.projects.${app.project}.destinationNamespaces;
      message =
        "app `${app.name}` targets namespace `${app.namespace}`, which is missing from AppProject "
        + "`${app.project}`'s destinations. Argo CD would reject the whole Application with "
        + "InvalidSpecError — including resources already healthy in that namespace. "
        + "Add `${app.namespace}` to `nixk3s.tenancy.projects.${app.project}.destinationNamespaces`.";
    }
    {
      assertion = !app.createNamespace || creatorsOf app.namespace == [ app.name ];
      message =
        "namespace `${app.namespace}` is created by more than one app: "
        + lib.concatStringsSep ", " (creatorsOf app.namespace)
        + ". Two Applications owning one Namespace fight over it; let one app create it, "
        + "or anchor it in the tenancy layer and set `createNamespace = false` on all of them.";
    }
    {
      # A1. Five backings now, and still exactly one per volume.
      assertion = lib.all (st: backingCount st == 1) (stateEntries app);
      message =
        "app `${app.name}` has a `state` entry backed by none or several of `claim`, `hostPath`, "
        + "`configMap`, `secret` and `emptyDir`. A volume needs exactly one backing: two is two "
        + "volumes wearing one name, and none is not storage.";
    }
    {
      assertion = lib.all (st: st.claim == null || !(lib.hasInfix "/" st.claim)) (stateEntries app);
      message =
        "app `${app.name}` gives a claim value containing `/`. `state.<name>.claim` is the NAME of an "
        + "existing PersistentVolumeClaim; if you meant a directory on the node, that is `hostPath`.";
    }
    {
      # A2 and C7's second half: two more name fields, the same rule.
      assertion = lib.all (
        st:
        (st.configMap == null || !(lib.hasInfix "/" st.configMap))
        && (st.secret == null || !(lib.hasInfix "/" st.secret))
      ) (stateEntries app);
      message =
        "app `${app.name}` gives a `state.<name>.configMap` or `state.<name>.secret` containing `/`. "
        + "Both are NAMES of objects that already exist — never a path, and never the content. A path "
        + "inside the container is `mountPath`; a path on the node is `hostPath`.";
    }
    {
      assertion = lib.all (st: st.hostPath == null || lib.hasPrefix "/" st.hostPath) (stateEntries app);
      message = "app `${app.name}` has a `state.<name>.hostPath` that is not absolute.";
    }
    {
      # EXISTS FOR WHAT IT FORCES. `hostPathType` describes a directory on the
      # node, so `volumesOf` reads it on the hostPath side of the backing chain
      # and nowhere else — which means a volume backed any other way had its
      # value accepted, discarded, and never type-checked.
      # `strayHostPathTypes` reads it for every entry, and the guard that falls
      # out of the reading is real too: a `hostPathType` beside a claim is a
      # fact about a backing this volume does not have.
      assertion = strayHostPathTypes app == [ ];
      message =
        "app `${app.name}` sets `hostPathType` on state that is not backed by a node path ("
        + lib.concatMapStringsSep ", " (n: "`state.${n}`") (strayHostPathTypes app)
        + "). `hostPathType` describes a directory on the NODE; every other backing is decided "
        + "elsewhere, so the value would be dropped rather than honoured. Drop it, or back the "
        + "volume with a `hostPath`.";
    }
    {
      # A3, widened by companions: "neither" is legal for a volume only another
      # container mounts, and the guard that a volume must be READ by somebody
      # is the next assertion.
      assertion = lib.all (st: !(st.mountPath != null && st.mounts != [ ])) (stateEntries app);
      message =
        "app `${app.name}` gives both `mountPath` and `mounts` on one `state` entry. `mountPath` is the "
        + "single-mount shorthand for exactly what `mounts` says at length; giving both is two answers "
        + "to one question.";
    }
    {
      # C4. Only reachable now that `mountPath` may be null.
      assertion = unmountedVolumes app == [ ];
      message =
        "app `${app.name}` declares state no container in the pod mounts ("
        + lib.concatMapStringsSep ", " (n: "`state.${n}`") (unmountedVolumes app)
        + "). Give it a `mountPath`, a `mounts` list, or a view on a companion or init container — a "
        + "volume nothing reads is a typo, not a declaration.";
    }
    {
      assertion = lib.all (st: st.mountPath == null || lib.hasPrefix "/" st.mountPath) (stateEntries app);
      message = "app `${app.name}` has a `state.<name>.mountPath` that is not absolute.";
    }
    {
      # A4 and C9's first half.
      assertion = lib.all (m: lib.hasPrefix "/" m.mountPath) (
        lib.concatMap (st: st.mounts) (stateEntries app) ++ otherMountRecords app
      );
      message =
        "app `${app.name}` has a mount whose `mountPath` is not absolute. A mount path is a "
        + "container-internal absolute path, and the kubelet rejects anything else at admission.";
    }
    {
      # A5 and C9's second half.
      assertion = lib.all (m: m.subPath == null || relativeAndClean m.subPath) (
        lib.concatMap (st: st.mounts) (stateEntries app) ++ otherMountRecords app
      );
      message =
        "app `${app.name}` has a `subPath` that is absolute or contains `..`. A subPath is a path WITHIN "
        + "the volume and is relative by definition; the kubelet refuses both forms, and an absolute one "
        + "is almost always a `mountPath` written in the wrong field.";
    }
    {
      # A6, per CONTAINER rather than per app: three containers legitimately
      # mount one directory, and a pod-wide form would reject that.
      assertion = lib.all (v: duplicateMountPaths v.mounts == [ ]) (containerMountViews app);
      message =
        "app `${app.name}` mounts two volumes on one path inside one container: "
        + lib.concatMapStringsSep "; " (
          v: "`${v.cname}` at " + lib.concatMapStringsSep ", " (p: "`${p}`") (duplicateMountPaths v.mounts)
        ) (lib.filter (v: duplicateMountPaths v.mounts != [ ]) (containerMountViews app))
        + ". `volumeMounts` merges on the path, so one of them is invisible and which one depends on "
        + "emission order.";
    }
    {
      # A7.
      assertion = collidingStateKeys app == [ ];
      message =
        "app `${app.name}` has `state` keys that collide with the ordinal keys of a multi-mount volume ("
        + lib.concatMapStringsSep ", " (n: "`${n}`") (collidingStateKeys app)
        + "). The second and later mounts of a volume take the key `<volume>-NN`, so a volume already "
        + "named that would silently lose one of them. Rename one of the volumes.";
    }
    {
      # C6.
      assertion = lib.all (st: st.items == { } || st.configMap != null || st.secret != null) (
        stateEntries app
      );
      message =
        "app `${app.name}` gives `items` on state that is not backed by a `configMap` or a `secret`. "
        + "Those are the only backings that have keys to project; anywhere else it describes a "
        + "projection that does not exist, and would be dropped rather than honoured.";
    }
    {
      # C7's first half.
      assertion = lib.all (st: lib.all relativeAndClean (lib.attrValues st.items)) (stateEntries app);
      message =
        "app `${app.name}` gives an `items` path that is absolute or contains `..`. The path is where the "
        + "key lands INSIDE the volume, so it is relative by definition — an absolute one is a "
        + "`mountPath` written in the wrong field.";
    }
    {
      # A12.
      assertion = lib.all (st: st.ownership != "kubelet" || (durable st && identityOf app != null)) (
        stateEntries app
      );
      message =
        "app `${app.name}` asks the kubelet to take ownership of a volume that is not durable, or does so "
        + "without an identity that resolves. Chowning a ConfigMap, a Secret or a scratch directory is "
        + "meaningless, and chowning to nothing is a no-op that reads as a setting.";
    }
    {
      assertion = lib.all (sec: !(lib.hasInfix "/" sec.secret)) (secretEntries app);
      message =
        "app `${app.name}` gives a secret value containing `/`. `secrets.<name>.secret` is the NAME of an "
        + "existing Secret — never a path, and never the content.";
    }
    {
      assertion = lib.all (sec: sec.envFrom || sec.env != { } || sec.mountPath != null) (
        secretEntries app
      );
      message =
        "app `${app.name}` references a Secret without consuming it. Set `envFrom`, name keys in `env`, "
        + "or give a `mountPath` — a reference nothing reads is a typo, not a declaration.";
    }
    {
      # `containers = null` means "the app's own container"; `containers = [ ]` means NO container,
      # which is not a weaker version of the same thing but the total absence of delivery. The
      # assertion above is satisfied by `envFrom`/`env`/`mountPath` on the ENTRY, and
      # `unknownSecretConsumers` below only rejects names that do not exist — an empty list names
      # nothing, so it clears both and renders green. What ships is a container whose `env` is
      # `null`: the credential is declared, the Secret is real, the app starts, and it starts
      # WITHOUT the secret. That failure surfaces as the app misbehaving at runtime for a reason
      # nothing in the declaration points at, which is the exact shape this spine exists to refuse.
      assertion = lib.all (sec: sec.containers == null || sec.containers != [ ]) (secretEntries app);
      message =
        "app `${app.name}` sets `secrets.<name>.containers = [ ]`, which names NO container, so the "
        + "Secret is delivered to nothing. Omit `containers` for the app's own container, or name the "
        + "containers that consume it.";
    }
    {
      assertion = lib.all (sec: sec.mountPath == null || lib.hasPrefix "/" sec.mountPath) (
        secretEntries app
      );
      message = "app `${app.name}` has a `secrets.<name>.mountPath` that is not absolute.";
    }
    {
      # C5.
      assertion = unknownSecretConsumers app == [ ];
      message =
        "app `${app.name}` names Secret consumers it does not declare as containers: "
        + lib.concatMapStringsSep ", " (c: "`${c}`") (unknownSecretConsumers app)
        + ". A typo there silently withholds a credential, and the app fails later, further from the "
        + "cause. The app's own container is `${app.name}`.";
    }
    {
      # Per container, over that container's own `env`.
      assertion = envCollisions app == [ ];
      message =
        "app `${app.name}` defines these variables both in `env` and from a Secret, on one container: "
        + lib.concatStringsSep ", " (lib.unique (envCollisions app))
        + ". One of them would silently win.";
    }
    {
      # A11.
      assertion =
        lib.intersectLists (identityEnvNames app) (
          lib.attrNames app.env ++ lib.attrNames (secretKeyEnv app app.name)
        ) == [ ];
      message =
        "app `${app.name}` spells its identity into a variable it also defines in `env` or from a Secret: "
        + lib.concatStringsSep ", " (
          lib.intersectLists (identityEnvNames app) (
            lib.attrNames app.env ++ lib.attrNames (secretKeyEnv app app.name)
          )
        )
        + ". One would silently win, and the loser is the single numeric authority for this identity.";
    }
    {
      # A8.
      assertion = app.identity == null || app.identity == "root" || platform.identities ? ${app.identity};
      message =
        "app `${app.name}` runs as identity `${toString app.identity}`, which "
        + "`nixk3s.appPlatform.identities` does not define. An identity silently dropped is a pod running "
        + "as root with nothing in the tree saying so. Define the role, or say `identity = \"root\"` out "
        + "loud if that is what this image needs.";
    }
    {
      # A9.
      assertion = !(platform.identities ? "root");
      message =
        "`nixk3s.appPlatform.identities` defines a role called `root`. That name is reserved by this "
        + "grammar as the sentinel an app uses to say its image must start as uid 0, and shadowing it "
        + "would turn that statement into an ordinary lookup.";
    }
    {
      # A10.
      assertion = !(usesEnvIdentity app) || identityOf app != null;
      message =
        "app `${app.name}` names an `identityEnv` variable but has no identity that resolves to numbers. "
        + "The variable would carry nothing: the NAME is a fact about the image, and the NUMBER comes "
        + "from the registry entry `identity` names.";
    }
    {
      # A13 / C8, per container.
      assertion = lib.all (c: c.security.allowPrivilegeEscalation != true) (containerSecurities app);
      message =
        "app `${app.name}` sets `allowPrivilegeEscalation = true` on "
        + lib.concatMapStringsSep ", " (c: "`${c.cname}`") (
          lib.filter (c: c.security.allowPrivilegeEscalation == true) (containerSecurities app)
        )
        + ". Every term in `security` RESTRICTS; there is no way to grant here, and that is what makes "
        + "the claim checkable rather than a slogan.";
    }
    {
      # A14.
      assertion = !app.singleWriter || app.replicas == 1;
      message =
        "app `${app.name}` declares `singleWriter` and ${toString app.replicas} replicas. `Recreate` "
        + "serializes the ROLLOUT, not the replica count you asked for — the two live copies this term "
        + "exists to prevent would run side by side anyway.";
    }
    {
      # C1.
      assertion = lib.length (lib.unique (containerNames app)) == lib.length (containerNames app);
      message =
        "app `${app.name}` declares two containers with one name (in `${app.name}` itself, `companions` "
        + "or `init`). The API server refuses such a pod, and inside an attrset the collision is "
        + "invisible: one of them simply does not exist.";
    }
    {
      # C2.
      assertion = duplicatePortNames app == [ ];
      message =
        "app `${app.name}` claims these port names on more than one container: "
        + lib.concatMapStringsSep ", " (n: "`${n}`") (duplicatePortNames app)
        + ". Kubernetes requires a container port name to be unique across the whole POD, and a "
        + "`targetPort` by name would reach whichever container the attribute sort put last — which is "
        + "not a decision anybody made.";
    }
    {
      # C3.
      assertion = undeclaredMountKeys app == [ ];
      message =
        "app `${app.name}` mounts volumes it does not declare, on a companion or init container: "
        + lib.concatMapStringsSep ", " (n: "`${n}`") (undeclaredMountKeys app)
        + ". A volume is declared once, on the app, in `state` (or as `secret-<name>` from "
        + "`secrets.<name>.mountPath`), and mounted wherever it is needed. The kubelet would refuse the "
        + "pod; this is the cheaper place to find out.";
    }
    {
      # Per container, because a probe reads a socket through its OWN
      # container's port table.
      assertion = strayProbePorts app == [ ];
      message =
        "app `${app.name}` probes a port the probing container does not declare: "
        + lib.concatMapStringsSep ", " (p: "`${p}`") (strayProbePorts app)
        + ". A probe on a neighbour's port renders a number that happens to work and a declaration that "
        + "lies.";
    }
    {
      # EXISTS FOR WHAT IT FORCES, and for what it then says. `mkService` is the
      # only reader of `servicePort`, and it now sits behind `rendersService` —
      # so on a port that declines to be published the value is discarded before
      # anything forces it, and its type is never checked. Reading it here
      # forces it whichever branch the render takes. The guard that falls out of
      # the reading is real too: a `servicePort` on an unpublished port
      # describes an entry of a Service that will never carry it.
      assertion = lib.all (e: e.p.servicePort == null || e.p.publish) (podPortEntries app);
      message =
        "app `${app.name}` names a `servicePort` on a port it does not publish ("
        + lib.concatMapStringsSep ", " (e: "`${e.where}`") (
          lib.filter (e: e.p.servicePort != null && !e.p.publish) (podPortEntries app)
        )
        + "). `servicePort` is the number the SERVICE carries, and an unpublished port never reaches "
        + "one — the value would be dropped rather than honoured. Publish the port, or drop the number.";
    }
    {
      # "There is nothing to expose" must now mean nothing PUBLISHED.
      assertion = app.exposure == "internal" || publishedPorts app != { };
      message =
        "app `${app.name}` declares exposure `${app.exposure}` but publishes no ports. There is nothing "
        + "to expose: either no container declares one, or every one of them sets `publish = false`.";
    }
    {
      assertion = app.wake == null || app.scaling == "scale-to-zero";
      message =
        "app `${app.name}` names a wake front but has `scaling = \"always\"`. An always-on app is never "
        + "asleep, so there is nothing to wake.";
    }
    {
      # EXISTS FOR WHAT IT FORCES. `mkDeployment` renders `replicas` behind an
      # `mkIf` on `scaling == "always"`, so on a scale-to-zero app the value is
      # discarded unevaluated and its type is never checked — `replicas = "two"`
      # rendered green. The count is the FIRST term on purpose: that forces it
      # in both modes, so its type stops depending on the render still reading
      # it in the other one.
      #
      # The guard it makes is the mirror of the `wake` one above: a count
      # declared on an app that sleeps is a number nothing will ever render.
      assertion = app.replicas == 1 || app.scaling == "always";
      message =
        "app `${app.name}` declares ${toString app.replicas} replicas but has "
        + "`scaling = \"scale-to-zero\"`. The wake front owns the replica count of a sleeping app — this "
        + "number is not rendered and never reaches the cluster. Drop it, or make the app "
        + "`scaling = \"always\"`.";
    }
    {
      assertion = !(app.gpu && app.scaling == "scale-to-zero") || wakeFrontOf app == "sablier";
      message =
        "app `${app.name}` needs the GPU and scales to zero, so its wake front must be `sablier`: the "
        + "first request has to block until the pod actually holds the device and be answered by the app "
        + "itself, which a front that admits the request earlier cannot do.";
    }
    {
      assertion = !app.gpu || platform.gpuResourceName != null;
      message =
        "app `${app.name}` needs the GPU, but `nixk3s.appPlatform.gpuResourceName` is unset. Name the "
        + "resource your device plugin advertises; guessing it would schedule the pod with no device and "
        + "no error.";
    }
    {
      assertion = offendingStrings app == [ ];
      message =
        "app `${app.name}` contains an address literal in "
        + lib.concatMapStringsSep ", " (
          s: "`${s.where}` (${lib.concatStringsSep ", " (addressLiterals s.value)})"
        ) (offendingStrings app)
        + ". An app declares needs; addresses are fleet facts and belong to whatever allocates them. "
        + "Reach other services by DNS name, and let the private layer supply anything numeric.";
    }
  ];

in
{
  inherit mkAssertions;
}
