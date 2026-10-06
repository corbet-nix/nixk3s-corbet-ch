# SPDX-License-Identifier: MIT OR Apache-2.0
{
  cfg,
  catalogue,
  lib,
  config,
  options,
}:
let
  surfaceOptions = {
    enable = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = ''
        Whether to render this surface. Declaring the attribute is declaring the surface, so this
        defaults to true; set false to park a declaration without rendering it.
      '';
    };

    face = lib.mkOption {
      type = lib.types.enum (lib.attrNames catalogue);
      description = ''
        WHICH FACE, from the catalogue. Available: ${lib.concatStringsSep ", " (lib.attrNames catalogue)}.

        The enum is the boundary made unwritable rather than refused: a workload this repository
        does not catalogue is not a rejected value here, it is not a value at all.
      '';
    };

    version = lib.mkOption {
      type = lib.types.str;
      description = ''
        Which version this surface runs, used as the image tag. Required, and defaulted nowhere:
        a floating tag is not a default anybody can pick on somebody else's behalf.
      '';
    };

    image = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      description = ''
        A whole image reference, overriding the catalogue's repository and this surface's
        version. This is where a digest pin goes, and pinning by digest is what makes two syncs
        of an identical rendered tree run identical code.
      '';
    };

    namespace = lib.mkOption {
      type = lib.types.str;
      description = ''
        Namespace this surface lands in. Required and guessed nowhere: which namespaces exist is
        one cluster's shape.
      '';
    };

    createNamespace = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = ''
        Whether this surface anchors its namespace. Defaults to false, because creating a
        namespace is claiming something that outlives every workload in it — and where a tenancy
        layer already anchors it, the claim is somebody else's.
      '';
    };

    project = lib.mkOption {
      type = lib.types.str;
      default = cfg.project;
      defaultText = lib.literalExpression "config.nixk3s.cockpit.project";
      description = "Delivery project this surface's Application belongs to.";
    };

    slot = lib.mkOption {
      type = lib.types.nullOr lib.types.ints.unsigned;
      default = null;
      description = ''
        THE POSITION this surface holds in the fleet's ordered identity space, handed to the band
        model when that module is part of the render. Not an address — the layers underneath map
        it into however many address spaces the fleet keeps, which is why nothing here moves one.
        The VALUE is a fleet fact and belongs to the consumer.
      '';
    };

    exposure = lib.mkOption {
      type = lib.types.enum [
        "internal"
        "nb"
        "public"
      ];
      default = "internal";
      description = ''
        Who can reach it, as a CLASS rather than an address. Defaults to the closed answer: a
        face nobody has thought about is not on the internet.
      '';
    };

    scaling = lib.mkOption {
      type = lib.types.enum [
        "always"
        "scale-to-zero"
      ];
      default = "always";
      description = ''
        Whether this surface may idle to zero replicas.

        The catalogue records what is KNOWN about sleeping for a given face — how cold the start
        is, and what has and has not been established about what it does while nobody is looking.
        Whether it sleeps is a deployment's call, because the wake path is one cluster's routing
        and this repository cannot see whether that path is healthy.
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
        Which front wakes it from zero. Meaningless unless `scaling = "scale-to-zero"`, and its
        absence there is warned about: nothing brings the surface back.
      '';
    };

    adopt = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = ''
        Render this surface's Application with server-side apply and diff, for taking over
        objects that already exist. A face is usually the OLDEST thing in a cluster — it was
        running before anybody wrote a module for it — so this is the ordinary way one arrives
        here, and it is still a deployment's fact rather than the software's.
      '';
    };

    posixIdentity = lib.mkOption {
      default = null;
      description = ''
        The identity an image that starts as root DROPS to, as the two numbers it reads. Required
        exactly when the catalogue says the face works that way, and refused otherwise — an
        identity nothing reads is worse than none.

        The NAMES of the variables are knowledge and live in the catalogue. The NUMBERS are the
        shape of somebody's /etc/passwd and the ownership of somebody's directory, so they arrive
        from the consumer, exactly like a node path.
      '';
      type = lib.types.nullOr (
        lib.types.submodule {
          options = {
            uid = lib.mkOption {
              type = lib.types.ints.unsigned;
              description = "Numeric user id the entrypoint drops to.";
            };
            gid = lib.mkOption {
              type = lib.types.ints.unsigned;
              description = "Numeric group id.";
            };
          };
        }
      );
    };

    state = lib.mkOption {
      default = { };
      description = ''
        What backs each directory the catalogue says this face writes, keyed by the SAME names.
        Backing a directory the face does not write, or leaving one it does write unbacked, is an
        eval error rather than a surprise at runtime.
      '';
      type = lib.types.attrsOf (
        lib.types.submodule {
          options = {
            claim = lib.mkOption {
              type = lib.types.nullOr lib.types.str;
              default = null;
              description = "An existing PersistentVolumeClaim, by name. Nothing here creates one.";
            };
            hostPath = lib.mkOption {
              type = lib.types.nullOr lib.types.str;
              default = null;
              description = "A directory on the node. Pins the surface to whichever node holds it.";
            };
            hostPathType = lib.mkOption {
              type = lib.types.enum [
                "Directory"
                "DirectoryOrCreate"
              ];
              default = "Directory";
              description = ''
                Whether the node path must already exist. Defaults to the refusing answer, and for a
                directory the catalogue marks as one that must already hold data, the creating answer
                is refused outright: a face that starts against an empty directory is not a failed
                start, it is a healthy pod with none of your data in it.
              '';
            };

            emptyStartAccepted = lib.mkOption {
              type = lib.types.nullOr lib.types.str;
              default = null;
              example = "the live volume already carries this backing and the object may not roll yet";
              description = ''
                WHY this deployment takes the risk the catalogue refuses, in a sentence. Setting it
                turns that refusal into a warning at every render and an entry in
                `nixk3s.cockpit.emptyStartAccepted`; leaving it `null` (the default) leaves the
                refusal a refusal.

                THERE IS EXACTLY ONE HONEST REASON and the module holds the declaration to it. An
                object that ALREADY EXISTS carries the backing it was created with, and changing
                that field is a manifest change — which on a face whose database forces `Recreate`
                stops the pod before starting the new one. A declaration adopting such an object
                cannot write the safe value without scheduling the outage, and pretending otherwise
                would mean either a silent rollout or an adoption that never happens.

                So it is fenced on four sides rather than trusted: it demands a REASON rather than a
                boolean, it is refused unless the surface is `adopt`ing something, it is refused
                where nothing would have been refused anyway (an acknowledgement of a risk nobody is
                taking outlives the risk and starts reading as permission), and it warns at every
                render for as long as it stands. What it is NOT is a way to make the catalogue's
                knowledge optional: the risk does not go away because a deployment described it.
              '';
            };
          };
        }
      );
    };

    probes = lib.mkOption {
      default = { };
      example = lib.literalExpression ''
        { startup   = { periodSeconds = 3; failureThreshold = 40; timeoutSeconds = 5; };
          readiness = { periodSeconds = 5; failureThreshold = 30; timeoutSeconds = 5; };
        }
      '';
      description = ''
        HOW PATIENT each probe is on THIS cluster, keyed by the SAME names the catalogue uses.
        Budgeting a probe the catalogue does not name, or leaving one it does name unbudgeted, is
        an eval error rather than a surprise at runtime — and a probe the catalogue REFUSES
        cannot be budgeted at all, with its reason quoted back.

        THE SPLIT, and why the numbers are here rather than in the catalogue. Which probes a face
        needs, and what answers them, is true of the software wherever it runs. A threshold is a
        stopwatch held against one cluster's disks: the first-boot migration that finishes inside
        ninety seconds on a mirror of SSDs takes minutes on a loaded spindle, and a number
        measured on somebody else's hardware is a restart loop on yours. Nothing is defaulted, for
        the same reason a floating tag is not a default — a patience nobody measured is not a
        value anyone may pick on somebody else's behalf.
      '';
      type = lib.types.attrsOf (
        lib.types.submodule {
          options = {
            initialDelaySeconds = lib.mkOption {
              type = lib.types.ints.unsigned;
              default = 0;
              description = ''
                Delay before the first probe. The one number with a default, because zero is not a
                measurement — it is the absence of a delay, and a probe that starts immediately and
                is allowed to fail is the shape every budget below already describes.
              '';
            };
            periodSeconds = lib.mkOption {
              type = lib.types.ints.positive;
              description = "Interval between probes.";
            };
            failureThreshold = lib.mkOption {
              type = lib.types.ints.positive;
              description = ''
                Consecutive failures before the verdict is acted on. With `periodSeconds` this is
                the whole budget: their product is how long a slow start is tolerated before the
                container is restarted or held out of the Service.
              '';
            };
            timeoutSeconds = lib.mkOption {
              type = lib.types.ints.positive;
              description = "How long one probe may take before it counts as failed.";
            };
          };
        }
      );
    };

    env = lib.mkOption {
      type = lib.types.attrsOf lib.types.str;
      default = { };
      description = ''
        Environment this deployment adds, merged over what the catalogue sets. Values only —
        anything secret belongs in a Secret and arrives through `secrets`. The variables that
        describe the container's own insides, and the ones that carry the identity, are the
        catalogue's and setting one here is an eval error rather than an override.
      '';
    };

    secrets = lib.mkOption {
      default = { };
      description = ''
        Secrets this surface consumes, keyed by the Secret's own name, each naming which of its
        keys becomes which variable. Named rather than carried: nothing in this repository can
        hold a secret's contents, which is what makes a declaration written here publishable.
      '';
      type = lib.types.attrsOf (
        lib.types.submodule {
          options.env = lib.mkOption {
            type = lib.types.attrsOf lib.types.str;
            default = { };
            example = {
              EXAMPLE_ENCRYPTION_KEY = "encryption-key";
            };
            description = "`<VARIABLE> = \"<key in the Secret>\"`, rendered as a `secretKeyRef`.";
          };
        }
      );
    };
  };

in
{
  inherit surfaceOptions;
}
