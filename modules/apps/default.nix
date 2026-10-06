# SPDX-License-Identifier: MIT OR Apache-2.0
# nixk3s.apps — the app grammar: a shared vocabulary for declaring WHAT AN APP
# NEEDS, from which this module renders the Kubernetes objects.
#
# WHY A GRAMMAR AT ALL. Every hand-written workload module re-implements the
# same scaffolding: an `image`, a `port`, a namespace, then a couple of hundred
# lines hand-building a Deployment and a Service that differ from the next
# app's in about six places. That repetition IS the missing abstraction. Here
# an app declares its needs in a dozen lines and this module renders the rest,
# so the six places that actually differ are the only six things anyone writes.
#
# AN APP IS NOT A PLANE. The sibling deployment project states the principle
# this module obeys: keeping the boot object BELOW the configuration plane
# preserves two independent axes without pretending either role is a plane. An
# app sits below the cluster plane in exactly that way. So there is no
# `cluster`, no `target`, no `host` option here and there never will be: an app
# does not name where it runs. It declares needs; the cluster it is rendered
# into is a property of the render, not of the app.
#
# AN APP IS ONE POD, WHICH MAY HOLD SEVERAL CONTAINERS. `companions` run beside
# the app's own container for the pod's life and `init` containers run to
# completion before it. Neither is a WORKLOAD: nothing here renders a second
# Deployment, a second Service, or any object carrying a `spec.selector`. That
# is the load-bearing half — a selector is IMMUTABLE, so a grammar-generated
# one applied to a live object is a rejected apply and a permanently SyncFailed
# Application, while a pod TEMPLATE is mutable and changing it is a rollout.
#
# THE PUBLIC/PRIVATE BOUNDARY — the reason this vocabulary can live in a public
# repository at all:
#
#   An app declares NEEDS. Someone else supplies the VALUES.
#
# Options are parameters. This repository declares them; a private consumer
# sets them — exactly the way `namespace` already works. What must never happen
# is a fleet fact getting BAKED IN here: no address, no slot, no octet, no UID,
# no storage path appears in this file or in any public declaration written
# against it. Four of those are structurally impossible to write at all:
#
#   - `exposure` is a CLASS (`internal` / `nb` / `public`), never an address.
#     Services render `ClusterIP`, always; nothing here reaches
#     `loadBalancerIP`, `externalIPs` or `nodePort`.
#   - `state.<name>.claim`, `state.<name>.configMap`, `state.<name>.secret` and
#     `secrets.<name>.secret` are NAMES of objects that already exist. A value
#     containing `/` fails eval — that is what a storage path looks like when
#     someone tries to smuggle one through a name field.
#   - `identity` is a ROLE ("this app runs as an unprivileged user"), and WHICH
#     user that is on this fleet lives in `appPlatform.identities`. No uid, gid
#     or fsGroup VALUE can be written on an app.
#   - Free-text values (`image`, `env`, `command`, `args`, on every container in
#     the pod) are scanned for IP literals and rejected. Container-local
#     addresses (`0.0.0.0`, loopback) are allowed, because those are facts
#     about a container, not a network.
#
# A CONTAINER IMAGE IS ALWAYS THE CONSUMER'S VALUE — the app's own and every
# companion's and init container's alike. This module names no image, ever,
# which is exactly what separates a declarable init container from a
# synthesized `dependsOn` wait: the latter would have to CHOOSE an image, and a
# public module naming one is a fleet fact with the serial numbers filed off.
#
# `state.<name>.hostPath` is the one term whose VALUE is unavoidably a path —
# because two thirds of real apps are backed that way, and a grammar that
# cannot say so is a grammar people bypass. It is a parameter like any other:
# the app declares it needs a path, the private consumer passes one in.
#
# TWO WAYS OUT, both deliberate and both visible:
#
#   1. TYPED MERGE (preferred). A consumer's private module defines more fields
#      on the very objects rendered here — `applications.<app>.resources...` —
#      and the module system merges them. That is how a pinned ClusterIP, a
#      bare wait-for-a-port init container, a `serviceAccountName`, or a
#      pod-spec knob this vocabulary has no term for gets set, without any of
#      it entering the public declaration.
#   2. `raw` — YAML documents passed through with no typing and no schema
#      defaults injected, for whole objects the grammar has no term for at all
#      (a wake-front CR, a ConfigMap). It is deliberately NOT scanned, so it is
#      the one place the boundary stops being enforced: hence every app that
#      uses it warns at render, and `appPlatform.rawEscapeHatchApps` lists them
#      so the number is countable rather than a vague worry. An abstraction
#      people route around is worse than one visible hatch.
#
# WHAT A SIBLING MODULE MUST READ, recorded here because getting it wrong is
# silent: "does this app have an in-cluster address" is `app.rendersService`,
# NOT `app.ports != { }`. Those stopped being the same statement the moment a
# companion could hold the published port and a port could decline to be
# published. There is exactly one authority and this is it.
#
# THE TWO TENANCY LESSONS, paid for in production and encoded here so they
# cannot be rediscovered (see modules/tenancy for the long form):
#
#   1. An Argo CD Application whose target namespace is missing from its
#      AppProject's `destinations` does not degrade gracefully — it goes to
#      `InvalidSpecError` and refuses to sync AT ALL, including for healthy
#      resources already in that namespace. Whenever the tenancy module is in
#      the same render, every app here is CHECKED against its project's
#      destination list and fails eval if it would be stranded. Rendering an
#      app that cannot sync is worse than not rendering it.
#   2. A namespace holding live/stateful contents MUST carry `Prune=false`, or
#      a manifest slip elsewhere in the tree makes Argo CD read the Namespace
#      itself as no-longer-desired and cascade-delete everything inside it.
#      Every namespace this grammar creates is stamped `Prune=false`
#      explicitly, and no option can turn that off.
{ lib, config, ... }:
let
  inherit (import ./address-scan.nix { inherit lib config; })
    cfg
    platform
    tenancy
    tenancyActive
    builtinProject
    addressLiterals
    offendingStrings
    ;
  inherit
    (import ./topology.nix {
      inherit
        cfg
        platform
        volumesOf
        lib
        ;
    })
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
  inherit (import ./port-types.nix { inherit lib config; }) portType mountType;
  inherit
    (import ./state-types.nix {
      inherit
        durable
        mountType
        lib
        config
        ;
    })
    stateType
    secretType
    ;
  inherit (import ./probe-types.nix { inherit lib; })
    containerSecurityOptions
    probeOptions
    resourceOptions
    ;
  inherit
    (import ./container-types.nix {
      inherit
        portType
        mountType
        containerSecurityOptions
        probeOptions
        resourceOptions
        lib
        ;
    })
    companionType
    initType
    ;
  inherit
    (import ./app-type.nix {
      inherit
        cfg
        platform
        tenancy
        durable
        portType
        stateType
        secretType
        containerSecurityOptions
        probeOptions
        resourceOptions
        companionType
        initType
        lib
        config
        ;
    })
    appType
    ;
  inherit
    (import ./render.nix {
      inherit
        platform
        secretEntries
        recreates
        identityOf
        usesEnvIdentity
        wantsFsGroup
        nodePinned
        selectorOf
        labelsOf
        gpuLimits
        publishedPorts
        secretConsumers
        volumeReadOnlyOf
        lib
        ;
    })
    secretKeyEnv
    volumesOf
    containerMountViews
    mkDeployment
    mkService
    mkNamespace
    ;
  inherit
    (import ./validation.nix {
      inherit
        otherContainers
        containerNames
        declaredVolumes
        secretKeyEnv
        lib
        ;
    })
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
  inherit
    (import ./assertions.nix {
      inherit
        platform
        tenancy
        tenancyActive
        builtinProject
        addressLiterals
        offendingStrings
        wakeFrontOf
        stateEntries
        secretEntries
        durable
        backingCount
        identityOf
        usesEnvIdentity
        strayHostPathTypes
        creatorsOf
        containerNames
        duplicatePortNames
        publishedPorts
        podPortEntries
        unmountedVolumes
        secretKeyEnv
        volumesOf
        containerMountViews
        mkDeployment
        mkService
        relativeAndClean
        duplicateMountPaths
        collidingStateKeys
        containerSecurities
        otherMountRecords
        undeclaredMountKeys
        unknownSecretConsumers
        strayProbePorts
        envCollisions
        identityEnvNames
        lib
        ;
    })
    mkAssertions
    ;
  inherit
    (import ./warnings.nix {
      inherit
        platform
        stateEntries
        nodePinned
        containerMountViews
        shadowedMounts
        lib
        ;
    })
    mkWarnings
    ;
  inherit
    (import ./application.nix {
      inherit
        mkDeployment
        mkService
        mkNamespace
        mkAssertions
        mkWarnings
        lib
        ;
    })
    mkApplication
    ;

in
import ./declarations.nix {
  inherit
    tenancy
    enabledApps
    appType
    mkApplication
    lib
    config
    ;
}
