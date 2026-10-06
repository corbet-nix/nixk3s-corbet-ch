# SPDX-License-Identifier: MIT OR Apache-2.0
{
  tenancy,
  enabledApps,
  appType,
  mkApplication,
  lib,
  config,
}:

{
  options.nixk3s.appPlatform = {
    defaultProject = lib.mkOption {
      type = lib.types.str;
      default = "apps";
      description = ''
        AppProject an app lands in when it does not say otherwise. Matches the
        tenancy module's third tier, where anything that merely runs on the
        cluster belongs.
      '';
    };

    labelPrefix = lib.mkOption {
      type = lib.types.str;
      default = "nixk3s.dev";
      description = ''
        DNS-style prefix for this grammar's own labels (`<prefix>/exposure`,
        `/scaling`, `/wake`, `/gpu`, `/node-pinned`, `/runs-as-root`). Override
        it to a domain you control if you would rather not carry this one into
        your manifests.
      '';
    };

    gpuResourceName = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      example = "amd.com/gpu";
      description = ''
        Extended resource your GPU device plugin advertises (`amd.com/gpu`,
        `nvidia.com/gpu`, ...). Deliberately UNSET: an app declares that it
        needs the GPU, while what the cluster calls the device is a cluster
        fact. A wrong guess here is silent — the pod schedules happily with no
        device — so an app with `gpu = true` fails eval until this is named.
      '';
    };

    hostPathNodeSelector = lib.mkOption {
      type = lib.types.attrsOf lib.types.str;
      default = { };
      example = lib.literalExpression ''{ "kubernetes.io/hostname" = "the-node-with-the-disks"; }'';
      description = ''
        Node selector stamped on every app whose `state` is backed by a node
        path. Which node that is happens to be a fleet fact, so it is set once,
        privately, instead of appearing in each app.

        Empty by default (a single-node cluster does not need it) and warned
        about per app, because the pin exists whether or not it is written down:
        the path only exists on one node, and a second node turns an implicit
        pin into an app that starts in the wrong place against an empty
        directory.
      '';
    };

    identities = lib.mkOption {
      type = lib.types.attrsOf (
        lib.types.submodule (
          { config, ... }: {
            options = {
              uid = lib.mkOption {
                type = lib.types.ints.unsigned;
                description = "Numeric user id this role is on this fleet.";
              };

              gid = lib.mkOption {
                type = lib.types.ints.unsigned;
                description = "Numeric group id.";
              };

              fsGroup = lib.mkOption {
                type = lib.types.ints.unsigned;
                default = config.gid;
                defaultText = lib.literalExpression "gid";
                description = ''
                  Supplementary group the kubelet applies to a volume that asked
                  for it (`state.<name>.ownership = "kubelet"`). Defaults to the
                  group, and is rendered ONLY when some volume asks — never by
                  default.
                '';
              };
            };
          }
        )
      );
      default = { };
      example = lib.literalExpression ''
        { unprivileged-app = { uid = 4242; gid = 4242; }; }
      '';
      description = ''
        THE IDENTITY REGISTRY: role name -> what that role IS, numerically, on
        this fleet. EMPTY HERE FOREVER, and holding NOTHING BUT NUMBERS.

        An app names a role and says which SHAPE it wants that role in
        (`security.*`, `identityEnv.*`); which uid a role is, is the shape of
        somebody's /etc/passwd and belongs to whoever owns it — the same split
        as `hostPathNodeSelector` and `gpuResourceName`, and the same split the
        module header already states for `namespace` and `state.<n>.hostPath`.

        The classes live on the app and the numbers live here on purpose. Live
        pod securityContexts are heterogeneous SUBSETS — one app carries three
        fields, the next carries two different ones, a third carries only a
        seccomp profile — so a registry that also owned the booleans would hand
        every app that shares a role the same bundle, and each of them would
        then force half of it back off.

        Several apps normally share one role, which is the point: this is where
        "these six apps are the same user" is written down ONCE. The role name
        `root` is reserved by the grammar and may not be defined here.
      '';
    };

    rawEscapeHatchApps = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      readOnly = true;
      default = lib.attrNames (lib.filterAttrs (_: app: app.raw != [ ]) enabledApps);
      defaultText = lib.literalExpression "every enabled app with a non-empty `raw`";
      description = ''
        Apps still carrying verbatim manifests through the `raw` escape hatch.
        Read-only, and the point of it is that it is COUNTABLE: an escape hatch
        nobody measures becomes the architecture. A consumer can assert on this
        list to keep the number going down.
      '';
    };

    multiContainerApps = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      readOnly = true;
      default = lib.attrNames (
        lib.filterAttrs (_: app: app.companions != { } || app.init != [ ]) enabledApps
      );
      defaultText = lib.literalExpression "every enabled app declaring companions or init containers";
      description = ''
        Apps whose pod holds more than one container. Read-only, and COUNTABLE
        on purpose, for the same reason `rawEscapeHatchApps` is.

        A multi-container vocabulary is a large surface, and whether it earns
        that surface is a NUMBER rather than an argument. If this list stays at
        one entry, the honest reading is that the minimal-surface shape was
        right and this should be reverted before a second app depends on it. A
        consumer can assert on the list either way.
      '';
    };
  };

  options.nixk3s.apps = lib.mkOption {
    type = lib.types.attrsOf appType;
    default = { };
    description = ''
      Apps, keyed by name. Each declares WHAT IT NEEDS — an image, ports, an
      exposure class, whether it scales to zero, which existing claims or node
      paths hold its state, which existing Secrets it consumes, which identity
      it runs as — and this module renders the Argo CD Application, an optional
      Namespace, a Deployment whose pod may hold several containers, and (when
      any container publishes a port) a Service.

      The vocabulary is need-shaped: a declaration written against it names
      objects, roles and classes, and takes any fleet fact as a parameter its
      consumer supplies. See the header of this module for the boundary in full,
      and for the two ways out of the grammar when an app needs something it has
      no term for.
    '';
    example = lib.literalExpression ''
      {
        example-app = {
          namespace = "example-apps";
          image = "registry.example.com/example/app:1.2.3@sha256:...";
          ports.http.number = 8080;
          exposure = "public";
          identity = "unprivileged-app";
          state.data = { claim = "example-app-data"; mountPath = "/data"; };
          secrets.credentials.env.APP_PASSWORD = "password";
          probes.readiness = { port = "http"; path = "/healthz"; };
        };
      }
    '';
  };

  config.applications = lib.mapAttrs (_: mkApplication) enabledApps;
}
