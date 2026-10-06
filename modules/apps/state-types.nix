# SPDX-License-Identifier: MIT OR Apache-2.0
{
  durable,
  mountType,
  lib,
  config,
}:
let
  stateType = lib.types.submodule {
    options = {
      claim = lib.mkOption {
        type = lib.types.nullOr lib.types.str;
        default = null;
        description = ''
          NAME of an existing PersistentVolumeClaim to mount. A name, never a
          path: which storage backs the claim is decided outside the app, and a
          value containing `/` fails eval.

          This grammar never CREATES the claim, and that is the point: the claim
          outlives the app, so its existence is not the app's to declare.
        '';
      };

      hostPath = lib.mkOption {
        type = lib.types.nullOr lib.types.str;
        default = null;
        description = ''
          Path on the NODE to mount instead of a claim. The other durable
          backing, and in practice the more common one — most self-hosted apps
          sit on a directory somebody already curates.

          IT PINS THE POD TO A NODE. The path only exists on the node that has
          it, so the app can only ever run there. On a single-node cluster that
          is invisible; the day a second node joins, this app either becomes
          unschedulable elsewhere or — worse — runs there against a different
          or empty directory. Set `nixk3s.appPlatform.hostPathNodeSelector` and
          the pin becomes an explicit `nodeSelector` instead of a surprise; the
          rendered objects also carry a `<prefix>/node-pinned` label either way.

          The VALUE is a fleet fact and belongs to the private consumer that
          passes it in. A public declaration takes it as a parameter (exactly
          like `namespace`) and never writes one down.
        '';
      };

      hostPathType = lib.mkOption {
        type = lib.types.enum [
          "Directory"
          "DirectoryOrCreate"
          "File"
          "FileOrCreate"
          "Socket"
          "CharDevice"
          "BlockDevice"
        ];
        default = "Directory";
        description = ''
          `hostPath.type` for a hostPath backing. `Directory` (the default)
          refuses to start the pod when the path is missing, which is the safe
          answer for state that must already exist; `DirectoryOrCreate` creates
          an empty one, and is how an app silently comes up with no data.

          FOR A HOSTPATH BACKING ONLY. Which storage backs a claim is decided
          outside the app, so setting this beside any other backing fails eval
          instead of being dropped on the way to the manifest.
        '';
      };

      configMap = lib.mkOption {
        type = lib.types.nullOr lib.types.str;
        default = null;
        description = ''
          NAME of an existing ConfigMap to mount. A name, never content and
          never a path: a value containing `/` fails eval, exactly as for
          `claim`.

          THIS GRAMMAR NEVER CREATES THE CONFIGMAP, and the refusal is
          deliberate rather than an omission. A ConfigMap's `data` is file
          CONTENT, and content is not vocabulary — a `data` attrset is exactly
          where site configuration would arrive disguised as an app need, and
          the address scan catches literals, not names. Render the object as a
          typed resource on this same Application
          (`applications.<app>.resources.configMaps`, already schema-checked),
          and NAME it here.

          NOT DURABLE: a ConfigMap-backed volume does not make the app a single
          writer, does not force `Recreate`, and does not pin the pod.
        '';
      };

      secret = lib.mkOption {
        type = lib.types.nullOr lib.types.str;
        default = null;
        description = ''
          NAME of an existing Secret to mount AS A VOLUME. A name, never content
          and never a path: a value containing `/` fails eval, exactly as for
          `claim` and `configMap`. Nothing in this vocabulary can express a
          secret's value, and nothing ever will.

          WHY THIS EXISTS BESIDE `secrets.<name>.mountPath`. That term is the
          blunt one and says so: it mounts the WHOLE Secret as a DIRECTORY, one
          file per key, into the app's own container, under a volume whose name
          this grammar derives. The moment the same Secret has to land on ONE
          exact filename — a config overlay dropped beside the app's own config,
          where mounting a directory would cover the directory it lands in — or
          in more than one container, it needs `mounts`, `subPath`, `items` and
          a per-container view: the vocabulary `state` already has. Growing a
          parallel copy of that under `secrets` would be two spellings of one
          concept, and the pod spec would be where they disagreed.

          `secrets.<name>` remains the CONSUMPTION noun (envFrom, named env
          keys, and its whole-directory convenience). `state.<name>` is the
          VOLUME noun, now with five backings.

          NOT DURABLE: a Secret-backed volume does not make the app a single
          writer, does not force `Recreate`, and does not pin the pod.
        '';
      };

      emptyDir = lib.mkOption {
        type = lib.types.bool;
        default = false;
        description = ''
          A writable scratch directory that lives and dies with the pod — for
          the path an image insists on writing to and nobody wants to keep. It
          is the honest answer to "this has to be writable", where a claim or a
          node path would be a lie about what the data is worth.

          NOT DURABLE: does not force `Recreate` and does not pin the pod.
        '';
      };

      items = lib.mkOption {
        type = lib.types.attrsOf lib.types.str;
        default = { };
        example = {
          "app.conf" = "app.conf";
        };
        description = ''
          WHICH KEYS of the backing ConfigMap or Secret this volume projects,
          and under WHAT FILENAME, as `<key in the object> = "<relative path in
          the volume>"`. Empty (the default) projects every key under its own
          name.

          Two reasons it is a need and not a knob. It NARROWS: a `subPath` mount
          picks one file out of the volume, but the VOLUME still carries every
          other key, so an unrelated credential ends up readable on a tmpfs
          inside the container, invisibly, because the mount looked narrow. And
          it RENAMES: an image that insists on a filename gets it here instead
          of through a wrapper.

          Still no content: a key is a NAME, and the path is container-internal
          and RELATIVE by definition — an absolute value, or one containing
          `..`, fails eval, exactly like `mountType.subPath`. Rendered as a list
          ordered by key, deterministically, because the kubelet's `items` is a
          list and this grammar emits no positional key.

          For a `configMap` or `secret` backing only. Beside a claim, a node path
          or a scratch directory it describes a projection that backing does not
          have, and fails eval rather than being silently dropped.
        '';
      };

      ownership = lib.mkOption {
        type = lib.types.enum [
          "site-curated"
          "kubelet"
        ];
        default = "site-curated";
        description = ''
          WHO OWNS THE FILES, which decides whether anything chowns them.

            - `site-curated` (the default) — somebody outside the cluster owns
              this directory and nothing here touches it. No `fsGroup` is
              rendered on account of this volume.
            - `kubelet` — let the kubelet take group ownership, rendering the
              resolved identity's `fsGroup` on the POD securityContext.

          THE DEFAULT IS THE LOAD-BEARING HALF. `fsGroup` makes the kubelet
          RECURSIVELY CHOWN the volume on EVERY pod start. On a claim nothing
          else touches that is merely slow; on a node path somebody curates
          outside the cluster it destroys ownership that was set there
          deliberately. The omission is the default, and asking for it is
          something a person types.

          Only meaningful on a durable backing: asking the kubelet to chown a
          ConfigMap, a Secret or an emptyDir fails eval rather than being
          dropped.
        '';
      };

      mountPath = lib.mkOption {
        type = lib.types.nullOr lib.types.str;
        default = null;
        description = ''
          Absolute path INSIDE the container where this volume is mounted — the
          single-mount form, and still the one almost every app wants. Leave it
          null and give `mounts` when one volume shows up in several places,
          and leave BOTH null for a volume only a companion or an init
          container reads.
        '';
      };

      mounts = lib.mkOption {
        type = lib.types.listOf mountType;
        default = [ ];
        example = lib.literalExpression ''
          [ { mountPath = "/app/config";  subPath = "config"; }
            { mountPath = "/app/data";    subPath = "data"; }
            { mountPath = "/app/logs";    subPath = "logs"; }
          ]
        '';
        description = ''
          SEVERAL mounts out of this ONE volume, in order, instead of the
          single `mountPath`. At most one of `mountPath` and `mounts` per entry
          — and a volume no container in the pod reads at all fails eval, since
          that is a typo rather than a declaration.

          Declaring N volumes instead is NOT the same pod spec and usually not
          the same app: an image whose data tree is one curated directory wants
          one volume and N views of it, and anything that touches the whole
          tree (an ownership fixup, a backup companion) needs the tree to exist
          as one mount.

          A LIST rather than an attrset because the order is written down here
          and the render keeps it: the first mount takes the volume's own name
          as its key and the rest take a zero-padded ordinal, so the attribute
          sort reproduces exactly what is written and every existing overlay
          keyed on the volume name still lands.
        '';
      };

      readOnly = lib.mkOption {
        type = lib.types.bool;
        default = false;
        description = "Mount read-only. ORed with each mount's own `readOnly`.";
      };
    };
  };

  secretType = lib.types.submodule (
    { name, ... }: {
      options = {
        secret = lib.mkOption {
          type = lib.types.str;
          default = name;
          description = ''
            NAME of an existing Secret. Naming a secret is a need; supplying it is
            the consumer's job — this grammar has no option that carries a
            secret's CONTENT, and never will, because everything it renders is
            committed to git. Where the Secret comes from (a sealed secret, an
            operator, kubectl) is outside the app's business.
          '';
        };

        envFrom = lib.mkOption {
          type = lib.types.bool;
          default = false;
          description = ''
            Inject every key in the Secret as an environment variable. Convenient,
            and blunt: the app gets whatever the Secret happens to contain, so a
            key added later lands in the process environment unannounced. Prefer
            `env` when you know the keys.
          '';
        };

        env = lib.mkOption {
          type = lib.types.attrsOf lib.types.str;
          default = { };
          example = {
            DATABASE_PASSWORD = "password";
          };
          description = ''
            Environment variables sourced from individual keys, as
            `<VARIABLE> = "<key in the Secret>"`. Renders `secretKeyRef`, so the
            value never passes through Nix or the rendered tree.
          '';
        };

        mountPath = lib.mkOption {
          type = lib.types.nullOr lib.types.str;
          default = null;
          description = ''
            Absolute path inside the container to mount the Secret at, one file
            per key. For apps that read credentials from a file rather than the
            environment. Mounted read-only.

            The blunt form on purpose: it mounts the WHOLE Secret as a DIRECTORY
            into the app's own container. For one exact filename, a `subPath`, a
            key projection or a view in more than one container, declare the
            Secret as a volume instead — `state.<name>.secret` — which is the
            same vocabulary every other volume already has.
          '';
        };

        containers = lib.mkOption {
          type = lib.types.nullOr (lib.types.listOf lib.types.str);
          default = null;
          example = [ "worker" ];
          description = ''
            WHICH CONTAINERS consume this Secret, by name. `null` (the default)
            means the app's OWN container — which is every app that has one, so
            the term is invisible until a pod grows a second process.

            It exists because once a pod has three containers, "which of them gets
            `secrets.db.env.PASSWORD`?" has an answer this grammar must state, and
            stating it only in a docstring while providing no way to change it is
            exactly the half-grammar shape this vocabulary exists to avoid.

            The default is the NARROW one on purpose: a web front in front of an
            application has no business holding the application's database
            credentials, and handing them over because the two share a pod widens
            the blast radius by default. Naming a container the app does not
            declare fails eval — a typo there silently withholds a credential and
            the app fails later, further from the cause.

            The Secret's NAME is stated once and the consumers are a list, rather
            than each container restating the name: the name is the one part that
            genuinely does not differ per consumer, and a second copy of it is a
            second thing to keep in step.

            It governs `envFrom` and `env` only. A `mountPath` here is the app's
            own container by definition; a Secret several containers mount as
            files is `state.<name>.secret`.
          '';
        };

        optional = lib.mkOption {
          type = lib.types.bool;
          default = false;
          description = ''
            Let the pod start when the Secret does not exist. Off by default: an
            app that silently starts without its credentials fails later, further
            from the cause.
          '';
        };
      };
    }
  );

in
{
  inherit stateType secretType;
}
