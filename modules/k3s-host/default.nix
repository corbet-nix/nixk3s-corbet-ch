# SPDX-License-Identifier: MIT OR Apache-2.0
{
  lib,
  config,
  pkgs,
  ...
}:

let
  cfg = config.nixk3s.host;

  nodeLabelFlags = lib.mapAttrsToList (name: value: "--node-label=${name}=${value}") cfg.nodeLabels;

  # --disable is a k3s SERVER-only flag; on an agent node k3s doesn't
  # recognize it at all, so only render it when this host is a server.
  disableFlags = lib.optionals (cfg.role == "server") (
    map (c: "--disable=${c}") cfg.disableComponents
  );
in
{
  options.nixk3s.host = {
    enable = lib.mkEnableOption "a declarative bare-metal k3s host";

    role = lib.mkOption {
      type = lib.types.enum [
        "server"
        "agent"
      ];
      default = "server";
      description = ''
        k3s role for this node. `"server"` runs the control plane (and, on a
        single-node cluster, also schedules workloads); `"agent"` joins an
        existing control plane as a worker only.
      '';
    };

    nodeLabels = lib.mkOption {
      type = lib.types.attrsOf lib.types.str;
      default = { };
      example = {
        "gpu" = "amd";
      };
      description = ''
        Kubernetes node labels applied via `--node-label=<key>=<value>` flags.

        The `"gpu" = "amd";` example is not an arbitrary placeholder: it is
        the cross-project convention this label key/value follows so a node
        matches the sibling GPU-sharing substrate's default nodeSelector out
        of the box. See <https://nixgpu.corbet.ch>.

        **Operational lesson (must read before relying on this):** k3s only
        applies `--node-label` at *first node registration*. On a node that
        is already registered in the cluster's datastore, changing this
        option and re-running `nixos-rebuild switch` updates the *declared*
        flag but does **not** change the live node object — the label silently
        stays whatever it was. If you add or rename a label here after first
        boot, you must also apply it once, live, with
        `kubectl label node <name> <key>=<value> --overwrite`. Forgetting
        this step does not error anywhere: every workload that selects on
        the label (nodeSelector/affinity) simply Pends forever with no
        obvious link back to this option.
      '';
    };

    airgapImages = lib.mkOption {
      type = lib.types.listOf lib.types.package;
      default = [ ];
      description = ''
        A list of container-image tarballs (e.g. the output of
        `pkgs.dockerTools.buildImage`/`streamLayeredImage`) to import into
        k3s's airgap image directory before the k3s service starts
        (`services.k3s.images`). Use this for cluster-internal images that
        have no public registry to pull from: the host builds the image into
        its own Nix closure, and k3s links it into
        `/var/lib/rancher/k3s/agent/images` so `imagePullPolicy: Never`
        deployments resolve locally. Nodes never build images themselves —
        the closure is built where it's built (e.g. CI/a build host) and
        shipped as a store path.
      '';
    };

    disableComponents = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [
        "traefik"
        "servicelb"
        "local-storage"
      ];
      description = ''
        k3s bundled components to disable via `--disable=<name>`. The default
        turns off k3s's batteries-included Traefik ingress, ServiceLB load
        balancer, and local-path storage provisioner — generic hygiene for a
        host that brings its own ingress, load-balancer, and storage
        provisioning through the GitOps spine instead of k3s's built-ins.
        Set to `[ ]` to keep everything k3s ships by default.

        **Server-only.** `--disable` is a k3s server flag; it has no meaning
        for an agent joining an existing control plane. This option is
        rendered into flags only when `role = "server"` — on an agent node
        it is silently ignored rather than passed through.
      '';
    };

    memorySwap = lib.mkOption {
      type = lib.types.nullOr (
        lib.types.enum [
          "NoSwap"
          "LimitedSwap"
        ]
      );
      default = null;
      description = ''
        Kubelet memory-swap behaviour (`memorySwap.swapBehavior` in a
        `KubeletConfiguration` drop-in under
        `/var/lib/rancher/k3s/agent/etc/kubelet.conf.d/`), or `null` to
        write no drop-in and keep k3s's defaults.

        `"LimitedSwap"` lets containers of Burstable pods swap (up to a
        per-container limit derived from the pod's memory request and the
        node's available swap); `"NoSwap"` opts out of swap explicitly.

        This module deliberately does not inject
        `--kubelet-arg=fail-swap-on=false`: callers managing `extraFlags`
        would risk duplicate flags. When enabling `"LimitedSwap"`, ensure
        `fail-swap-on=false` separately if it is not already set (it is
        k3s's default).
      '';
    };

    memorySwapDropInName = lib.mkOption {
      type = lib.types.str;
      default = "10-nixk3s-memory-swap.conf";
      description = ''
        Filename of the kubelet memory-swap drop-in inside
        `/var/lib/rancher/k3s/agent/etc/kubelet.conf.d/`. The default sorts
        after k3s's own `00-k3s-defaults.conf`, so it overrides the fields
        it names. Must be a non-empty filename without slashes (checked
        when `memorySwap` is set).
      '';
    };

    importImagesOnSwitch = {
      enable = lib.mkEnableOption "importing declared services.k3s.images into containerd on switch without restarting k3s";

      postImportUnit = lib.mkOption {
        type = lib.types.nullOr lib.types.str;
        default = null;
        description = ''
          Optional systemd unit triggered after the declared images are
          imported, via `systemctl --no-block restart <unit> || true` —
          for example an image-pruner unit. `null` triggers nothing.
        '';
      };

      waitAttempts = lib.mkOption {
        type = lib.types.ints.positive;
        default = 60;
        description = ''
          How many times to probe `k3s ctr version` (waiting for k3s /
          containerd to be up) before importing the declared images.
        '';
      };

      waitIntervalSeconds = lib.mkOption {
        type = lib.types.ints.positive;
        default = 5;
        description = "Seconds to wait between `k3s ctr version` probes.";
      };

      timeoutStartSec = lib.mkOption {
        type = lib.types.ints.positive;
        default = 600;
        description = ''
          `TimeoutStartSec` for the `k3s-agent-images-import` oneshot
          unit, bounding the wait plus the imports.
        '';
      };
    };

    extraFlags = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [ ];
      example = [ "--kubelet-arg=max-pods=250" ];
      description = ''
        Additional raw flags appended to `services.k3s.extraFlags`, for
        anything this module doesn't model as its own option (CIDR ranges,
        TLS SANs, kubelet args, a pinned node name/IP, a snapshotter choice,
        and so on all belong here until/unless they earn a dedicated
        option).
      '';
    };
  };

  config = lib.mkIf cfg.enable (
    lib.mkMerge [
      {
        services.k3s.enable = lib.mkDefault true;
        services.k3s.role = cfg.role;

        # Normal priority (not mkDefault): extraFlags is a list option, so a
        # consumer setting services.k3s.extraFlags at normal priority merges
        # with these rather than silently discarding the rendered node-label/
        # disable flags — the exact silent-Pending footgun documented above.
        services.k3s.extraFlags = nodeLabelFlags ++ disableFlags ++ cfg.extraFlags;

        services.k3s.images = lib.mkIf (cfg.airgapImages != [ ]) cfg.airgapImages;

        assertions = [
          {
            assertion =
              cfg.memorySwap == null
              || (cfg.memorySwapDropInName != "" && !(lib.hasInfix "/" cfg.memorySwapDropInName));
            message = "nixk3s.host.memorySwapDropInName must be a non-empty filename without slashes.";
          }
          {
            assertion =
              !(cfg.importImagesOnSwitch.enable && cfg.importImagesOnSwitch.postImportUnit != null)
              || cfg.importImagesOnSwitch.postImportUnit != "";
            message = "nixk3s.host.importImagesOnSwitch.postImportUnit must not be empty when set.";
          }
        ];
      }

      (lib.mkIf (cfg.memorySwap != null) {
        systemd.tmpfiles.rules = [
          "d /var/lib/rancher/k3s/agent/etc/kubelet.conf.d 0700 root root -"
          "f+ /var/lib/rancher/k3s/agent/etc/kubelet.conf.d/${cfg.memorySwapDropInName} 0600 root root - apiVersion: kubelet.config.k8s.io/v1beta1\\nkind: KubeletConfiguration\\nmemorySwap:\\n  swapBehavior: ${cfg.memorySwap}\\n"
        ];
      })

      (lib.mkIf (cfg.importImagesOnSwitch.enable && config.services.k3s.images != [ ]) {
        systemd.services.k3s-agent-images-import = {
          description = "Import the declared k3s agent images into containerd";
          wantedBy = [ "multi-user.target" ];
          after = [ "k3s.service" ];
          restartTriggers = map (i: "${i}") config.services.k3s.images;
          path = [
            config.services.k3s.package
            pkgs.coreutils
          ];
          serviceConfig = {
            Type = "oneshot";
            RemainAfterExit = true;
            TimeoutStartSec = cfg.importImagesOnSwitch.timeoutStartSec;
            Nice = 19;
            CPUSchedulingPolicy = "idle";
            IOSchedulingClass = "idle";
          };
          script = ''
            for _ in $(seq 1 ${toString cfg.importImagesOnSwitch.waitAttempts}); do k3s ctr version >/dev/null 2>&1 && break; sleep ${toString cfg.importImagesOnSwitch.waitIntervalSeconds}; done
            ${lib.concatMapStringsSep "\n" (
              i: "k3s ctr -n k8s.io images import ${lib.escapeShellArg "${i}"}"
            ) config.services.k3s.images}
            ${lib.optionalString (cfg.importImagesOnSwitch.postImportUnit != null)
              "${config.systemd.package}/bin/systemctl --no-block restart ${lib.escapeShellArg cfg.importImagesOnSwitch.postImportUnit} || true"
            }
          '';
        };
      })
    ]
  );
}
