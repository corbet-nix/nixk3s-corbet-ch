# SPDX-License-Identifier: MIT OR Apache-2.0
# Plain constructor arguments preserve the consumer module fixed point.
{
  lib,
  options,
  catalogue,
}:
let
  probeBudgetType = lib.types.submodule {
    options = {
      periodSeconds = lib.mkOption {
        type = lib.types.nullOr lib.types.ints.positive;
        default = null;
        description = "How often this cluster asks. Null takes the catalogue's interval.";
      };
      failureThreshold = lib.mkOption {
        type = lib.types.nullOr lib.types.ints.positive;
        default = null;
        description = ''
          How many consecutive failures this cluster absorbs before acting. Together with
          `periodSeconds` this is the whole patience budget, and it is the number that decides
          whether a slow start is tolerated or restarted into another slow start.
        '';
      };
      timeoutSeconds = lib.mkOption {
        type = lib.types.nullOr lib.types.ints.positive;
        default = null;
        description = ''
          How long ONE answer may take. Normally the catalogue's, because it is a property of the
          software answering rather than of the cluster asking — overridable because a cluster
          whose storage is slower makes the same software answer slower.
        '';
      };
      initialDelaySeconds = lib.mkOption {
        type = lib.types.nullOr lib.types.ints.unsigned;
        default = null;
        description = ''
          Delay before the first probe. Purely a deployment's, and almost always wrong: a startup
          probe expresses "not yet" far better, because it stops waiting the moment the app
          answers instead of always waiting the whole time.
        '';
      };
    };
  };

  backingType = lib.types.submodule {
    options = {
      claim = lib.mkOption {
        type = lib.types.nullOr lib.types.str;
        default = null;
        description = "An existing PersistentVolumeClaim, by name. Nothing here creates one.";
      };
      hostPath = lib.mkOption {
        type = lib.types.nullOr lib.types.str;
        default = null;
        description = "A directory on the node. Pins the workload to whichever node holds it.";
      };
      configMap = lib.mkOption {
        type = lib.types.nullOr lib.types.str;
        default = null;
        description = "An existing ConfigMap, by name, mounted as files. Nothing here creates one.";
      };
      secret = lib.mkOption {
        type = lib.types.nullOr lib.types.str;
        default = null;
        description = ''
          An existing Secret, by name, mounted as files. Nothing here creates one and nothing here
          can carry its content -- this names it, exactly like `credentials` does.
        '';
      };
      emptyDir = lib.mkOption {
        type = lib.types.bool;
        default = false;
        description = ''
          A scratch directory that lives and dies with the pod. The right answer for a cache and
          the wrong one for anything a restart must survive, which is why it is a backing somebody
          chooses rather than the thing you get by saying nothing.
        '';
      };
      ownership = lib.mkOption {
        type = lib.types.enum [
          "site-curated"
          "kubelet"
        ];
        default = "site-curated";
        description = ''
          WHO OWNS THE FILES, which decides whether anything chowns them. `site-curated` -- the
          default -- means somebody outside the cluster owns this directory and nothing here
          touches it. `kubelet` renders the resolved identity's fsGroup on the pod.

          THE DEFAULT IS THE LOAD-BEARING HALF. fsGroup makes the kubelet RECURSIVELY CHOWN the
          volume on EVERY pod start: on a claim nothing else touches that is merely slow, and on a
          node path somebody curates outside the cluster it destroys ownership set there
          deliberately. A catalogue that says a directory GROWS refuses it outright.
        '';
      };
      volumeName = lib.mkOption {
        type = lib.types.nullOr lib.types.str;
        default = null;
        description = ''
          What the rendered volume is CALLED, when the live object already calls it something else.
          Purely a cluster's history: a workload adopted from a hand-written manifest carries
          whatever name somebody typed, and renaming a volume in place is a rollout rather than an
          edit. Null takes the catalogue's own name for the directory.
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
          The hostPath type, when a node path is what backs it. `Directory` — the default, and the
          same default the grammar underneath uses — refuses to start the pod when the path is
          missing. `DirectoryOrCreate` makes an empty one instead, which for a workload whose whole
          state is one database file means coming up looking healthy with no data.
        '';
      };
      readOnly = lib.mkOption {
        type = lib.types.bool;
        default = false;
        description = ''
          Whether the mount is read-only. A catalogue that states read-only for a directory wins
          over this, because "this software only ever reads it" is knowledge rather than a choice.
        '';
      };
      sharedWith = lib.mkOption {
        type = lib.types.nullOr lib.types.str;
        default = null;
        description = ''
          Another catalogue state key whose PHYSICAL backing this directory shares. The target
          must own exactly one backing and may not itself share another key. Every member of a
          shared volume must state a distinct `subPath` and `mountOrder`.
        '';
      };
      subPath = lib.mkOption {
        type = lib.types.nullOr lib.types.str;
        default = null;
        description = ''
          The relative directory within the physical backing mounted at this catalogue path.
          Required for every member of a shared volume; absolute paths and `.`/`..` segments are
          refused.
        '';
      };
      mountOrder = lib.mkOption {
        type = lib.types.nullOr lib.types.ints.unsigned;
        default = null;
        description = ''
          This directory's position in the rendered mount list when several catalogue paths share
          one backing. Required and unique within that volume so adoption can preserve an existing
          pod's list exactly instead of inheriting attribute-name order.
        '';
      };
    };
  };

  # The four scalars, named once: what the app's own container costs and what a companion costs
  # are the same question asked about a different container.
  resourceScalars = {
    cpuRequest = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      example = "10m";
      description = ''
        CPU the scheduler must find for this container. A REQUEST is what placement is computed
        from, and a container with none is placed as if it were free.
      '';
    };
    memoryRequest = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      example = "16Mi";
      description = "Memory the scheduler must find for this container.";
    };
    cpuLimit = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      description = ''
        CPU ceiling. A CPU limit is a THROTTLE rather than a kill threshold, which is usually not
        what anybody wants -- an app that briefly needs more is made slower rather than stopped.
      '';
    };
    memoryLimit = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      example = "256Mi";
      description = ''
        Memory ceiling, which IS a kill threshold -- usually what a leaky application wants, and
        the reason this one is worth setting where the CPU one is not.
      '';
    };
  };

in
{
  inherit probeBudgetType backingType resourceScalars;
}
