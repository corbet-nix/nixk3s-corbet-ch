# SPDX-License-Identifier: MIT OR Apache-2.0
{
  durable,
  containerSecurityOptions,
  lib,
  config,
  name,
}:
{
  exposure = lib.mkOption {
    type = lib.types.enum [
      "internal"
      "nb"
      "public"
    ];
    default = "internal";
    description = ''
      WHO can reach this app, as a class — never an address:

        - `internal` — reachable inside the cluster only.
        - `nb`       — reachable to peers of the private overlay network
                       the cluster is a member of.
        - `public`   — reachable from the internet.

      Today the class is recorded on every rendered object as a label, so
      the front that implements it (an ingress, a tunnel, an overlay route)
      can select on it and be added without reshaping any app declaration.
      What the class NEVER becomes here is a number: no LoadBalancer
      address, no node port, no hostname. Those are fleet facts, allocated
      where fleet facts belong.
    '';
  };

  scaling = lib.mkOption {
    type = lib.types.enum [
      "always"
      "scale-to-zero"
    ];
    default = "always";
    description = ''
      `always` — a running replica count this app owns.
      `scale-to-zero` — idles at zero replicas; a wake front brings it up on
      demand. The rendered Deployment then carries NO replica count and the
      Argo CD Application ignores `/spec/replicas`, because the wake front
      owns that field: leave it in the manifest and every sync fights the
      autoscaler over it.

      The front's own object (an HTTP scaled object, a middleware) is NOT
      rendered here: it needs the hostname requests arrive on, which is a
      fleet fact. This grammar records the class; the layer that owns
      hostnames renders the front.
    '';
  };

  wake = lib.mkOption {
    type = lib.types.nullOr (
      lib.types.enum [
        "keda"
        "sablier"
      ]
    );
    default = null;
    description = ''
      Which wake front fronts a `scale-to-zero` app. `null` picks one:
      `sablier` when the app needs the GPU, `keda` otherwise. Meaningless
      for an `always` app, and setting it there fails eval rather than
      rendering a label about a front that will never exist.
    '';
  };

  gpu = lib.mkOption {
    type = lib.types.bool;
    default = false;
    description = ''
      This app claims the shared GPU. Two consequences: the app's OWN
      container requests one device (`nixk3s.appPlatform.gpuResourceName`,
      which the operator must name — nothing is guessed), and a
      scale-to-zero GPU app is fronted by `sablier`, not `keda`.

      The reason for that second one is the device, not the protocol: a
      request that arrives while the app is down must BLOCK until the pod
      actually holds the card, and be answered by the app itself. A front
      that admits the request earlier turns "the GPU is busy" into a
      five-hundred at the edge.

      The device request lands on the app's own container and nowhere else.
      A card requested twice in one pod is two claims on one device.
    '';
  };

  replicas = lib.mkOption {
    type = lib.types.ints.positive;
    default = 1;
    description = ''
      Replica count while running. Only meaningful with
      `scaling = "always"`; a scale-to-zero app's count belongs to its wake
      front and this value is not rendered — so declaring one there fails
      eval rather than quietly rendering nothing, exactly like naming a
      `wake` front on an always-on app.
    '';
  };

  singleWriter = lib.mkOption {
    type = lib.types.bool;
    default = false;
    description = ''
      Two live copies of this app at once are a hazard, so it takes
      `Recreate` even though it declares no durable `state` here.

      Durable state is the usual reason and is still derived
      automatically; it is a PROXY for the real property, and this is the
      real property said directly — for an app whose single-writer resource
      is somebody else's (a schema it migrates on every boot) or is inside
      its own process (an editing session the second copy has never seen).

      It can only ever ADD serialization. There is deliberately no term for
      the other direction: forcing `RollingUpdate` onto an app with a
      single-writer volume is the deadlock the derivation exists to
      prevent, where the new pod waits for a volume the old pod will not
      release until the new one is ready.
    '';
  };

  identity = lib.mkOption {
    type = lib.types.nullOr lib.types.str;
    default = null;
    example = "unprivileged-app";
    description = ''
      WHICH IDENTITY this app runs as, named as a ROLE — never as a number.
      "This app runs as an unprivileged user" is a fact about the app;
      WHICH unprivileged user is a fact about the fleet, so the app names
      the role and `nixk3s.appPlatform.identities` says what the role IS.
      Naming a role the site has not defined fails eval, exactly like
      `gpuResourceName`: an identity silently dropped is a pod running as
      root with nothing in the tree saying so.

      IT IS A POD PROPERTY, covering every container in the pod. There is no
      per-container identity: two containers sharing one volume under
      different uids is how they end up unable to read each other's files,
      and a container uid the pod does not have is a GRANT rather than a
      restriction.

      `"root"` is RESERVED and resolves to nothing. It is how an app whose
      image must start as uid 0 says so OUT LOUD — the rendered objects
      then carry a `<prefix>/runs-as-root` label, so the exception is
      countable instead of a comment somebody eventually deletes. The
      registry may not define a role of that name.

      `null` (the default) renders no identity at all, for an app that has
      no opinion.

      ADOPTING THIS TERM MEANS DELETING the app's private securityContext
      overlay in the SAME commit. Two definers of one path is a merge
      conflict at best and a silent winner at worst.
    '';
  };

  identityEnv = {
    user = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      example = "PUID";
      description = ''
        NAME of the environment variable this image reads its user id from,
        for the very common family that starts as root, chowns its own
        config and drops privileges itself.

        The variable NAME is a fact about the IMAGE and is public. The
        NUMBER it carries comes from the same registry entry `identity`
        names, so there is still exactly one numeric authority and an app
        never restates a uid in order to change spelling.

        Setting it means the identity is delivered as ENVIRONMENT INSTEAD
        OF as a securityContext: `runAsUser` is then not rendered, because
        an image that must start as root cannot also be told not to.
      '';
    };

    group = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      example = "PGID";
      description = "As `identityEnv.user`, for the group id.";
    };
  };

  # EVERY TERM HERE RESTRICTS. There is no `privileged`, no
  # `capabilities.add`, no `hostNetwork`, no `hostPID` and there will not
  # be: those GRANT, and what a cluster grants is not something an app
  # declares. An app that genuinely needs one keeps a private overlay line,
  # where somebody has to type it on purpose and a reader can count them.
  #
  # Every field is TRI-STATE. `null` means this grammar says nothing and
  # the field is absent from the manifest — which is what lets an app
  # reproduce exactly the subset its live object already carries, instead
  # of being handed a bundle it then has to force off.
  security = containerSecurityOptions // {
    runAsNonRoot = lib.mkOption {
      type = lib.types.nullOr lib.types.bool;
      default = null;
      description = ''
        Refuse to start if the effective user is 0. Rendered on the POD.
        Needs an identity the kubelet can check, or an image whose own USER
        is numeric and non-zero — set it with no `identity` and the pod is
        rejected at admission, which is why that combination warns.
      '';
    };

    seccomp = lib.mkOption {
      type = lib.types.nullOr (
        lib.types.enum [
          "RuntimeDefault"
          "Unconfined"
        ]
      );
      default = null;
      description = ''
        Seccomp profile, rendered as `securityContext.seccompProfile.type`
        on the POD. `Localhost` is deliberately absent from the enum: it
        names a profile FILE ON THE NODE, which is a fleet fact wearing an
        enum's clothes.
      '';
    };
  };

}
