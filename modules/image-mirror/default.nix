# SPDX-License-Identifier: MIT OR Apache-2.0
{
  config,
  lib,
  pkgs,
  ...
}:

let
  cfg = config.nixk3s.imageMirror;
  hostPort = "${cfg.host}:${toString cfg.port}";
  caLine = lib.optionalString (
    cfg.caPem != null
  ) ''ca = "${pkgs.writeText "image-mirror-ca.pem" cfg.caPem}"'';
  serverOf = r: if r == "docker.io" then "https://registry-1.docker.io" else "https://${r}";
  registryDirs = lib.concatMapStringsSep "\n" (r: ''
    write_registry ${lib.escapeShellArg r} ${lib.escapeShellArg (serverOf r)}
  '') cfg.registries;

  authBlock = ''
    token=$(cat ${lib.escapeShellArg (toString cfg.tokenFile)})
    auth=$(printf '%s:%s' ${lib.escapeShellArg cfg.user} "$token" | base64 -w0)
  '';
  headerBlock = ''

    [host."${cfg.scheme}://${hostPort}/v2/$reg".header]
      Authorization = "Basic $auth"
  '';

  script = pkgs.writeShellScript "k3s-image-mirror" ''
    set -eu
    PATH=${lib.makeBinPath [ pkgs.coreutils ]}
    sock=${lib.escapeShellArg cfg.containerdSocket}
    for _ in $(seq 1 ${toString cfg.waitAttempts}); do
      [ -S "$sock" ] && break
      sleep ${toString cfg.waitIntervalSeconds}
    done
    [ -S "$sock" ] || { echo "k3s-image-mirror: containerd socket never appeared" >&2; exit 1; }
    ${lib.optionalString (cfg.tokenFile != null) authBlock}
    mkdir -p ${lib.escapeShellArg cfg.certsDir}
    write_registry() {
      reg=$1 server=$2
      final=${lib.escapeShellArg cfg.certsDir}/$reg
      tmp=${lib.escapeShellArg cfg.certsDir}/.$reg.new
      rm -rf "$tmp"
      mkdir -p "$tmp"
    ${if cfg.tokenFile != null then "      umask 077" else ""}
      cat > "$tmp/hosts.toml" <<TOML
    server = "$server"

    [host."${cfg.scheme}://${hostPort}/v2/$reg"]
      capabilities = ["pull", "resolve"]
      override_path = true
      ${caLine}${lib.optionalString (cfg.tokenFile != null) headerBlock}
    TOML
      umask 022
      chmod 0755 "$tmp"
      rm -rf "$final"
      mv "$tmp" "$final"
    }
    ${registryDirs}
    echo "k3s-image-mirror: ${toString (lib.length cfg.registries)} registries mirrored through ${hostPort}"
  '';
in
{
  options.nixk3s.imageMirror = {
    enable = lib.mkEnableOption "containerd registry mirrors via hosts.toml";

    host = lib.mkOption {
      type = lib.types.str;
      description = "Hostname or IP of the mirror endpoint as in its certificate; required when enabled.";
    };

    port = lib.mkOption {
      type = lib.types.port;
      default = 5000;
      description = "Port of the mirror endpoint.";
    };

    scheme = lib.mkOption {
      type = lib.types.enum [
        "https"
        "http"
      ];
      default = "https";
      description = "Scheme of the mirror endpoint; \"http\" only for loopback or same-host mirrors.";
    };

    address = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      description = "Optional IP address written to networking.hosts for host when cluster DNS is not the node resolver.";
    };

    caPem = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      description = "Optional PEM CA certificate for verifying the mirror's TLS certificate.";
    };

    user = lib.mkOption {
      type = lib.types.str;
      default = "reader";
      description = "Username for Basic auth when tokenFile is set.";
    };

    tokenFile = lib.mkOption {
      type = lib.types.nullOr lib.types.path;
      default = null;
      description = "Optional runtime path holding the single-line mirror read token; when null, omits the Authorization header section.";
    };

    registries = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [
        "docker.io"
        "ghcr.io"
        "quay.io"
        "lscr.io"
        "registry.k8s.io"
        "codeberg.org"
        "docker.angie.software"
      ];
      description = "Upstream registries mirrored under /v2/<registry>.";
    };

    certsDir = lib.mkOption {
      type = lib.types.str;
      default = "/var/lib/rancher/k3s/agent/etc/containerd/certs.d";
      description = "Containerd certs.d directory that receives one hosts.toml per registry.";
    };

    containerdSocket = lib.mkOption {
      type = lib.types.str;
      default = "/run/k3s/containerd/containerd.sock";
      description = "Path of the containerd socket the script waits for before writing hosts.toml files.";
    };

    waitAttempts = lib.mkOption {
      type = lib.types.ints.positive;
      default = 150;
      description = "Number of attempts to wait for the containerd socket.";
    };

    waitIntervalSeconds = lib.mkOption {
      type = lib.types.ints.positive;
      default = 2;
      description = "Delay in seconds between containerd socket wait attempts.";
    };
  };

  config = lib.mkIf cfg.enable {
    assertions = [
      {
        assertion = cfg.host != "";
        message = "nixk3s.imageMirror.host must not be empty.";
      }
      {
        assertion = cfg.registries != [ ];
        message = "nixk3s.imageMirror.registries must not be empty.";
      }
      {
        assertion = builtins.all (r: r != "" && !(lib.hasInfix "/" r)) cfg.registries;
        message = "nixk3s.imageMirror.registries entries must be non-empty registry hostnames without slashes.";
      }
      {
        assertion = cfg.tokenFile == null || cfg.user != "";
        message = "nixk3s.imageMirror.user must not be empty when tokenFile is set.";
      }
      {
        assertion =
          cfg.certsDir != "" && lib.hasPrefix "/" cfg.certsDir && !(lib.hasSuffix "/" cfg.certsDir);
        message = "nixk3s.imageMirror.certsDir must be an absolute path without a trailing slash.";
      }
      {
        assertion = cfg.containerdSocket != "" && lib.hasPrefix "/" cfg.containerdSocket;
        message = "nixk3s.imageMirror.containerdSocket must be an absolute path.";
      }
    ];

    networking.hosts = lib.mkIf (cfg.address != null) { ${cfg.address} = [ cfg.host ]; };

    systemd.services.k3s-image-mirror = {
      description = "containerd registry mirrors (hosts.toml)";
      wantedBy = [ "multi-user.target" ];
      after = [ "k3s.service" ];
      partOf = [ "k3s.service" ];
      restartTriggers = [ script ];
      serviceConfig = {
        Type = "oneshot";
        RemainAfterExit = true;
        ExecStart = script;
      };
    };
  };
}
