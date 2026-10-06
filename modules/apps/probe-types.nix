# SPDX-License-Identifier: MIT OR Apache-2.0
{ lib }:
let
  probeType = lib.types.submodule {
    options = {
      port = lib.mkOption {
        type = lib.types.str;
        description = ''
          Name of one of THIS CONTAINER'S declared `ports` to probe. A probe
          reads a socket through one container's own port table, so naming a
          neighbour's port fails eval rather than rendering a number that
          happens to work and a declaration that lies.
        '';
      };

      path = lib.mkOption {
        type = lib.types.nullOr lib.types.str;
        default = null;
        description = ''
          HTTP path to GET. `null` (the default) probes the TCP socket instead
          — the right answer for anything that is not an HTTP server, and the
          honest one for an HTTP server with no cheap health endpoint.
        '';
      };

      initialDelaySeconds = lib.mkOption {
        type = lib.types.ints.unsigned;
        default = 0;
        description = "Delay before the first probe.";
      };

      periodSeconds = lib.mkOption {
        type = lib.types.ints.positive;
        default = 10;
        description = "Interval between probes.";
      };

      failureThreshold = lib.mkOption {
        type = lib.types.ints.positive;
        default = 3;
        description = ''
          Consecutive failures before the probe's verdict is acted on. This is
          the number that decides how long a slow start is tolerated
          (`periodSeconds * failureThreshold`), and the usual cause of a
          restart loop on a big application is leaving it at the default.
        '';
      };

      timeoutSeconds = lib.mkOption {
        type = lib.types.ints.positive;
        default = 1;
        description = "How long one probe may take before it counts as failed.";
      };
    };
  };

  ## ---------------------------------------------------------------------
  ## Option sets shared by every container in the pod
  ##
  ## Declared ONCE and spliced into the app and into every companion and init
  ## container. Splitting them would let them drift, and a hardening term that
  ## means something different on a companion is worse than none.
  ## ---------------------------------------------------------------------

  # The CONTAINER half of `security`. The POD half — `runAsNonRoot`, `seccomp`
  # — is deliberately NOT here: it is a property of the pod, so it stays on the
  # app and covers every container in it.
  containerSecurityOptions = {
    allowPrivilegeEscalation = lib.mkOption {
      type = lib.types.nullOr lib.types.bool;
      default = null;
      description = ''
        Rendered on the CONTAINER. `false` is the only value this grammar
        accepts; `true` fails eval, because it grants rather than restricts and
        this vocabulary only knows how to restrict.
      '';
    };

    readOnlyRootFilesystem = lib.mkOption {
      type = lib.types.nullOr lib.types.bool;
      default = null;
      description = ''
        Rendered on the CONTAINER. `false` is legal and is NOT the same as
        `null`: an image that must write outside its volumes needs the field
        stated, and a container whose live object does not carry it needs the
        field absent.
      '';
    };

    capabilitiesDrop = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [ ];
      example = [ "ALL" ];
      description = ''
        Capabilities to drop, rendered as `securityContext.capabilities.drop`
        on the CONTAINER. There is no `add`, here or anywhere: an added
        capability is a hole, and a hole is not something an app grants itself.

        There is likewise no per-container `runAsUser`, and its absence is the
        reason this whole vocabulary can claim to restrict. A container
        securityContext that names a uid the POD does not have is a GRANT
        relative to the pod — it is how an init container becomes root under an
        app that is not. That stays one additive typed-merge line on an object
        this grammar renders.
      '';
    };
  };

  probeOptions = {
    readiness = lib.mkOption {
      type = lib.types.nullOr probeType;
      default = null;
      description = ''
        Readiness probe for THIS container: gates Service endpoints and
        rollouts. Kubernetes holds the pod out of the Service until EVERY
        container is ready, which is why in a pod with a web front it is the
        FRONT's probe that decides when traffic arrives.

        It may only name a port THIS container declares.
      '';
    };

    liveness = lib.mkOption {
      type = lib.types.nullOr probeType;
      default = null;
      description = ''
        Liveness probe for THIS container. NEVER synthesized — a guessed
        liveness probe is the classic way to put a slow-starting app into a
        restart loop that looks like the app's fault. On a companion it
        restarts THAT container only, which is either exactly what you want or
        a restart loop nobody notices in the app's own logs, so it is written
        on purpose or not at all. Same port-ownership rule as `readiness`.
      '';
    };

    startup = lib.mkOption {
      type = lib.types.nullOr probeType;
      default = null;
      description = ''
        Startup probe for THIS container: suspends the liveness probe until it
        has come up once. The correct answer for a container whose first boot
        is slow (migrations, an index rebuild) but whose steady state is fast.
        Same port-ownership rule.
      '';
    };
  };

  resourceOptions = {
    requests = lib.mkOption {
      type = lib.types.attrsOf lib.types.str;
      default = { };
      example = {
        cpu = "10m";
        memory = "32Mi";
      };
      description = ''
        Compute the scheduler must find for THIS container. Per container, not
        per pod, because that is how the scheduler sums them — and a container
        with none is placed as if it were free, which is how a "small" companion
        becomes the reason a node is oversubscribed.
      '';
    };

    limits = lib.mkOption {
      type = lib.types.attrsOf lib.types.str;
      default = { };
      example = {
        memory = "256Mi";
      };
      description = ''
        Ceilings for THIS container. A memory limit is a kill threshold, which
        is usually what you want for a leaky app; a CPU limit is a throttle,
        which is usually not. A GPU device request (when the app declares
        `gpu`) lands on the app's OWN container only: the card is requested by
        the process that uses it, and a device request spread across a pod's
        containers is two claims on one device.
      '';
    };
  };

in
{
  inherit containerSecurityOptions probeOptions resourceOptions;
}
