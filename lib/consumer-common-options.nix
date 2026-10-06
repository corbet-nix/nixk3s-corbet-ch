# SPDX-License-Identifier: MIT OR Apache-2.0
# Plain constructor arguments preserve the consumer module fixed point.
{
  optionPathText,
  platform,
  workloads,
  probeBudgetType,
  backingType,
  resourceScalars,
  lib,
  config,
  options,
  namespace,
  catalogue,
  platformOption,
}:
let
  commonOptions = {
    enable = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = ''
        Whether to render this workload. Declaring the attribute is declaring the workload, so this
        defaults to true; set false to park a declaration without rendering it.
      '';
    };

    version = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      description = ''
        Which version this workload runs, used as the image tag alongside the catalogue's
        repository.

        THIS AND `image` ARE ALTERNATIVES rather than a pair: a whole reference already says what
        runs, and a version beside one chooses nothing. Stating NEITHER is refused -- there would
        be no way to know what to run, and defaulting it would be a guess about somebody else's
        cluster wearing a value's clothes.
      '';
    };

    image = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      description = ''
        Whole image reference, replacing the catalogue's repository plus `version`. Set it to PIN
        BY DIGEST, which is the only way two syncs of an identical rendered tree cannot run
        different code — the grammar warns while it is unpinned.
      '';
    };

    manifests = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [ ];
      description = ''
        Whole objects delivered under this workload's Application when its catalogue entry
        dispatches to the `manifest` kind. The factory treats rendered charts and custom resources
        alike: both are opaque YAML whose schema belongs to the producer, not to nixk3s.

        Refused on `app` and `reference` entries. An empty list on a manifest entry deliberately
        renders no Application and warns; that is the supported declaration for something another
        module in the same environment delivers.
      '';
    };

    companionImages = lib.mkOption {
      type = lib.types.attrsOf lib.types.str;
      default = { };
      description = ''
        Whole image references for companions that run an image OF THEIR OWN, keyed by the
        catalogue's name for the companion. Required for exactly those, and refused for the ones
        that share the application's installation: a process shipping inside the app's own image
        has no second build to pin, and naming one is a typo that renders a container nobody
        declared.
      '';
    };

    companionResources = lib.mkOption {
      type = lib.types.attrsOf (lib.types.submodule { options = resourceScalars; });
      default = { };
      description = ''
        What each companion costs on this hardware, keyed by the catalogue's name for it. One
        nobody sized asks for nothing, which renders no resources block at all rather than a zero
        -- a different and much worse claim.
      '';
    };

    initImages = lib.mkOption {
      type = lib.types.attrsOf lib.types.str;
      default = { };
      description = ''
        Whole image references for init steps that run an image of their own, keyed by the
        catalogue's name for the step. Same rule as `companionImages`, for the same reason: a step
        running the application's own image is pinned by the application's own reference, and a
        step running a tool is pinned by whoever chose the tool.
      '';
    };

    objectName = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      description = ''
        What the rendered objects are CALLED, when the live ones are called something other than
        this declaration's key. Purely a cluster's history -- renaming an object in place is a
        delete and a create, not an edit -- which is why it sits here and not in the catalogue.
      '';
    };

    replicas = lib.mkOption {
      type = lib.types.nullOr lib.types.ints.unsigned;
      default = null;
      description = ''
        How many copies run. Null leaves it to the platform, which is the honest default: a number
        here is a claim that this software tolerates being run more than once, and most of what
        this family catalogues does not.

        Refused outright on software the catalogue marks `singleWriter`, because two copies of
        that is not a scaling decision, it is two processes writing one store.
      '';
    };

    namespace = lib.mkOption {
      type = lib.types.str;
      default = platform.namespace;
      defaultText = lib.literalExpression "config.${optionPathText}.${platformOption}.namespace";
      description = "Namespace this workload lands in.";
    };

    createNamespace = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = ''
        Whether this workload anchors its namespace. Defaults to false, because workloads share a
        namespace by default and exactly one of them may own it.
      '';
    };

    project = lib.mkOption {
      type = lib.types.str;
      default = platform.project;
      defaultText = lib.literalExpression "config.${optionPathText}.${platformOption}.project";
      description = "Delivery project this workload's Application belongs to.";
    };

    slot = lib.mkOption {
      type = lib.types.nullOr lib.types.ints.unsigned;
      default = null;
      description = ''
        THE POSITION this workload holds in the fleet's ordered identity space. Not an address —
        the layers underneath map it into however many address spaces the fleet keeps, which is
        why nothing here moves one. The VALUE is a fleet fact and belongs to the consumer.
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
        workload nobody has thought about is not on the internet.
      '';
    };

    scaling = lib.mkOption {
      type = lib.types.enum [
        "always"
        "scale-to-zero"
      ];
      default = "always";
      description = ''
        Whether the workload may idle to zero replicas. The catalogue records whether sleeping is
        SAFE; whether it is WANTED is a deployment's call, because the wake path is one cluster's
        routing and a catalogue cannot see whether that path is healthy.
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
        absence there is warned about: nothing brings the workload back.
      '';
    };

    adopt = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = ''
        Whether this workload TAKES OVER objects that already exist in the cluster, rather than
        creating them. Renders the Application with server-side apply and server-side diff, so the
        delivery controller compares against what the API server actually holds instead of against
        a client-side reconstruction of it.

        IT IS A DEPLOYMENT'S FACT AND NOT THE CATALOGUE'S. Whether a Deployment of this name is
        already running — applied by an addon, by hand, or by the manifest this declaration
        replaces — is that cluster's HISTORY, not anything true about the software.

        It shrinks the diff; it does not make it zero. A rendered spec is never byte-identical to
        the YAML it replaces, and for a workload whose `state` forces `Recreate` a remaining diff
        is a sync and a sync is downtime. Render it, diff it against what is live, and decide
        knowingly.
      '';
    };

    harden = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = ''
        Whether to stamp the catalogue's hardening classes onto this pod.

        THE CLASSES ARE NOT DECLARABLE, and that is the point of the split: "needs no Linux
        capability", "never regains privilege", "runs under the default seccomp profile" are facts
        about the software, so they live in the catalogue and a deployment cannot loosen them by
        writing a different value. What a deployment genuinely owns is WHETHER the fields are
        rendered at all — a pod acquires a securityContext by being REPLACED, so an adoption
        renders exactly the subset its live objects already carry and turns the rest on in a commit
        that is allowed to roll.

        Defaults to true: the restrictive answer is the one you get for free, and the loose one is
        the one somebody has to type — and typing it warns, so it stays countable.
      '';
    };

    state = lib.mkOption {
      type = lib.types.attrsOf backingType;
      default = { };
      description = ''
        What backs each directory the catalogue says this workload writes, keyed by the SAME names.
        Backing a directory it does not write, or leaving one it does write unbacked, is an eval
        error rather than a surprise at runtime.
      '';
    };

    probes = lib.mkOption {
      type = lib.types.attrsOf probeBudgetType;
      default = { };
      example = lib.literalExpression "{ startup.failureThreshold = 60; }";
      description = ''
        THIS CLUSTER'S PATIENCE, keyed by the probe the catalogue already warrants. Everything
        unstated is the catalogue's, so a declaration carries only the numbers that differ here —
        and budgeting a probe the software does not warrant is an eval error rather than an
        attribute silently dropped on the way to the manifest.

        The case this exists for is not fine-tuning. It is a workload woken from zero with a
        request already held open, or a node whose disk is slow enough that the software's own
        patience is no longer enough: both are the CLUSTER being slow, not the software.
      '';
    };

    resources = resourceScalars;

    credentials = {
      secret = lib.mkOption {
        type = lib.types.nullOr lib.types.str;
        default = null;
        description = ''
          The NAME of an existing Secret delivering every credential variable the catalogue says
          this software reads. Nothing here creates it and nothing here can carry its content,
          which is what makes a declaration written against this module safe to publish.
        '';
      };
      keys = lib.mkOption {
        type = lib.types.attrsOf lib.types.str;
        default = { };
        example = lib.literalExpression ''{ DB_PASSWORD = "postgres-password"; }'';
        description = ''
          Per-variable overrides of the KEY inside the Secret, as `<VARIABLE> = "<key>"`. Defaults
          to the variable's own name. It renames the key for a variable the software already reads;
          it cannot invent the variable, and naming one the catalogue does not list is an error.
        '';
      };
      secrets = lib.mkOption {
        type = lib.types.attrsOf lib.types.str;
        default = { };
        example = lib.literalExpression ''{ SMTP_PASSWORD = "shared-mail-credentials"; }'';
        description = ''
          Per-variable overrides of WHICH SECRET delivers a credential, as
          `<VARIABLE> = "<secret name>"`. Everything unlisted comes from `secret`.

          This is not a convenience. A workload that reads one credential from a Secret another
          team owns and the rest from its own is a real arrangement, and a vocabulary that could
          only name one Secret would force the whole set into it -- which is how a Secret grows
          keys nobody meant to put there.
        '';
      };
    };

    requires = lib.mkOption {
      default = { };
      example = lib.literalExpression ''{ index.endpoint = "http://example-index:9200"; }'';
      description = ''
        WHERE each service this workload needs can be reached, keyed by the SAME names the
        catalogue uses. The catalogue says which variable carries the endpoint; this says what the
        endpoint is. Nothing here renders those services -- they have their own lifecycles, their
        own storage and their own owners.

        Leaving one out is refused rather than rendered: a workload that starts without knowing
        where its index is fails later and further from the cause.
      '';
      type = lib.types.attrsOf (
        lib.types.submodule {
          options = {
            endpoint = lib.mkOption {
              type = lib.types.str;
              example = "http://example-index:9200";
              description = ''
                The URL, NAMING A SERVICE. A literal address is refused: an address is one network on
                one day, and a workload holding a stale one fails silently rather than loudly.
              '';
            };
          };
        }
      );
    };

    publicUrl = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      example = "https://example.com";
      description = ''
        The URL this workload is reached at, for software that generates links to ITSELF -- a
        confirmation mail, a share link, an OAuth redirect. Only useful when the catalogue names a
        variable to carry it, and stating it where the catalogue names none is refused rather than
        quietly dropped.

        It is not an exposure term and grants nothing: `exposure` decides who can reach the
        workload, and this only tells the workload what to call itself.
      '';
    };

    identity = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      example = "media";
      description = ''
        WHO this workload runs as, as a ROLE and never a number. The grammar resolves the role
        against the consumer's own identity registry, which is the only thing that knows what uid
        a role means on a given fleet -- a number typed here would be a second authority on it, and
        the two would drift.

        Null means the image's own user, which is the honest default: a workload nobody has decided
        an identity for has not acquired one by omission.
      '';
    };

    env = lib.mkOption {
      type = lib.types.attrsOf lib.types.str;
      default = { };
      description = ''
        Extra plain environment, merged OVER whatever the catalogue supplies. Plain is the
        operative word: a credential belongs in a Secret and arrives through `credentials`.

        This is where capacity goes — heap sizes, cache sizes, worker counts. The catalogue
        supplies what the software needs in order to be CORRECT and never what it needs in order to
        be the right size, because only the consumer knows the hardware.
      '';
    };

    args = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [ ];
      description = "Extra entrypoint arguments, appended to whatever the catalogue supplies.";
    };
  };

in
{
  inherit commonOptions;
}
