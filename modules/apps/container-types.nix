# SPDX-License-Identifier: MIT OR Apache-2.0
{
  portType,
  mountType,
  containerSecurityOptions,
  probeOptions,
  resourceOptions,
  lib,
}:
let
  companionType = lib.types.submodule {
    options = {
      image = lib.mkOption {
        type = lib.types.str;
        description = ''
          Container image for this companion. PIN IT BY DIGEST, for the same
          reason the app's own image must be: two syncs of an identical
          rendered tree that run different code is exactly what this spine
          exists to prevent. A tag-only image renders fine and warns — per
          container, so a companion cannot slip an unpinned image past a
          warning that only ever looked at the app's own.

          The VALUE is the consumer's, like every other image reference here.
        '';
      };

      command = lib.mkOption {
        type = lib.types.listOf lib.types.str;
        default = [ ];
        description = "Entrypoint override for this container. Empty means the image's own. Scanned for address literals exactly like the app's.";
      };

      args = lib.mkOption {
        type = lib.types.listOf lib.types.str;
        default = [ ];
        description = "Arguments to the entrypoint. Scanned for address literals.";
      };

      env = lib.mkOption {
        type = lib.types.attrsOf lib.types.str;
        default = { };
        description = ''
          Plain environment for THIS container. PLAIN is the operative word,
          exactly as on the app: values are scanned for IP literals and
          rejected, and a secret belongs in the app's `secrets`, which says per
          container who consumes it.

          Reaching a neighbour in the same pod is `localhost`, which the scan
          allows because it is a fact about a container, not about a network.
        '';
      };

      ports = lib.mkOption {
        type = lib.types.attrsOf portType;
        default = { };
        description = ''
          Named ports THIS container listens on — the same `ports` the app has
          always had, on the container that actually holds them.

          The NAME is the pod's, not the container's: Kubernetes requires a
          container port name to be unique across a whole POD, which is exactly
          why a Service can target a companion without naming it —
          `targetPort: <name>` already resolves pod-wide. This grammar CHECKS
          that uniqueness instead of assuming it.

          Whether a port reaches the Service is `ports.<name>.publish`, not
          which container it is on.
        '';
      };

      mounts = lib.mkOption {
        type = lib.types.attrsOf (lib.types.listOf mountType);
        default = { };
        example = lib.literalExpression ''
          { html = [ { mountPath = "/srv/www"; readOnly = true; } ];
            conf = [ { mountPath = "/etc/web/web.conf"; subPath = "web.conf"; } ]; }
        '';
        description = ''
          THIS CONTAINER'S view of the app's volumes, keyed by the volume name
          the app declares in `state` (or `secret-<name>` for a Secret consumed
          through `secrets.<name>.mountPath`). The value is the same `mountType`
          list `state.<name>.mounts` takes, rendered through the same keying
          rule, because a mount is a mount wherever it lands. `readOnly` is ORed
          with the volume's own.

          A VOLUME IS DECLARED ONCE, ON THE APP, AND MOUNTED WHEREVER IT IS
          NEEDED. That split is the point: a volume is a pod fact (it decides
          `Recreate`, it decides the node pin), and a mount is a container fact.
          Three containers sharing one directory genuinely have three different
          mounts of it — read-write here, read-only there, one exact file
          somewhere else — which a per-volume list of container names cannot say
          without repeating the volume once per view.

          Naming a volume the app does not declare fails eval: the kubelet would
          refuse the pod, and this is the cheaper place to find out. A volume no
          container mounts at all also fails eval — it is a typo, not a
          declaration.
        '';
      };

      resources = resourceOptions;
      probes = probeOptions;
      security = containerSecurityOptions;
    };
  };

  initType = lib.types.submodule {
    options = {
      name = lib.mkOption {
        type = lib.types.str;
        description = ''
          Name of this init container, unique across every container in the pod.
          Stated rather than derived from a key, because this option is a list —
          and because the name is the merge key a private overlay writes
          against.
        '';
      };

      image = lib.mkOption {
        type = lib.types.str;
        description = "Container image. Pinned by digest, for the same reason as everything else here; the VALUE is the consumer's.";
      };

      command = lib.mkOption {
        type = lib.types.listOf lib.types.str;
        default = [ ];
        description = "Entrypoint override. Scanned for address literals.";
      };

      args = lib.mkOption {
        type = lib.types.listOf lib.types.str;
        default = [ ];
        description = "Arguments to the entrypoint. Scanned for address literals.";
      };

      env = lib.mkOption {
        type = lib.types.attrsOf lib.types.str;
        default = { };
        description = "Plain environment, scanned like every other free-text field. A secret belongs in the app's `secrets`, naming this container as a consumer.";
      };

      mounts = lib.mkOption {
        type = lib.types.attrsOf (lib.types.listOf mountType);
        default = { };
        description = "THIS CONTAINER'S view of the app's volumes, keyed by the `state` volume name. Identical in every respect to `companions.<name>.mounts` — same type, same keying, same guards.";
      };

      resources = resourceOptions;
      security = containerSecurityOptions;
    };
  };

in
{
  inherit companionType initType;
}
