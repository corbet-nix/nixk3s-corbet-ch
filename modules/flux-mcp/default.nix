# SPDX-License-Identifier: MIT OR Apache-2.0
{
  lib,
  config,
  pkgs,
  ...
}:

let
  cfg = config.nixk3s.fluxMcp;

  kubectl = "${config.services.k3s.package}/bin/k3s kubectl";

  kubeconfigScript = pkgs.writeShellScript "${cfg.unitName}-kubeconfig" ''
    set -euo pipefail
    ${kubectl} -n ${cfg.namespace} wait --for=create secret/${cfg.tokenSecretName} --timeout=-1s >/dev/null
    ${kubectl} -n ${cfg.namespace} wait --for=jsonpath='{.data.token}' secret/${cfg.tokenSecretName} --timeout=10m >/dev/null
    token=$(${kubectl} -n ${cfg.namespace} get secret ${cfg.tokenSecretName} -o jsonpath='{.data.token}' | ${pkgs.coreutils}/bin/base64 -d)
    cadata=$(${pkgs.coreutils}/bin/base64 -w0 ${lib.escapeShellArg (toString cfg.serverCaFile)})
    umask 077
    printf 'apiVersion: v1\nkind: Config\ncurrent-context: ${cfg.contextName}\nclusters:\n- name: ${cfg.contextName}\n  cluster:\n    server: ${cfg.apiServer}\n    certificate-authority-data: %s\ncontexts:\n- name: ${cfg.contextName}\n  context:\n    cluster: ${cfg.contextName}\n    user: ${cfg.serviceAccount}\nusers:\n- name: ${cfg.serviceAccount}\n  user:\n    token: %s\n' "$cadata" "$token" > "$RUNTIME_DIRECTORY/kubeconfig"
    unset token
    ${config.systemd.package}/bin/systemctl start --no-block ${lib.escapeShellArg "${cfg.unitName}.service"} || echo "${cfg.unitName}.service was not started"
  '';
in
{
  options.nixk3s.fluxMcp = {
    enable = lib.mkEnableOption "read-only Flux MCP server backed by a k3s ServiceAccount token";

    package = lib.mkPackageOption pkgs "fluxcd-operator-mcp" { };

    unitName = lib.mkOption {
      type = lib.types.str;
      default = "flux-mcp";
      description = "Base name for the `<unitName>.service` and `<unitName>-kubeconfig.service` systemd units and their runtime directories. Must not be empty when enabled.";
    };

    namespace = lib.mkOption {
      type = lib.types.str;
      default = "flux-system";
      description = "Kubernetes namespace holding the ServiceAccount token Secret. Must not be empty when enabled.";
    };

    serviceAccount = lib.mkOption {
      type = lib.types.str;
      default = "flux-mcp";
      description = "ServiceAccount name written into the generated kubeconfig. Must not be empty when enabled.";
    };

    tokenSecretName = lib.mkOption {
      type = lib.types.str;
      default = "${cfg.serviceAccount}-token";
      defaultText = lib.literalExpression ''"\${config.nixk3s.fluxMcp.serviceAccount}-token"'';
      description = "Kubernetes Secret holding the ServiceAccount token. Must not be empty when enabled.";
    };

    contextName = lib.mkOption {
      type = lib.types.str;
      default = "k3s";
      description = "Kubeconfig cluster and context name. Must not be empty when enabled.";
    };

    apiServer = lib.mkOption {
      type = lib.types.str;
      default = "https://127.0.0.1:6443";
      description = "Kubernetes API server URL written into the kubeconfig. Must not be empty when enabled.";
    };

    serverCaFile = lib.mkOption {
      type = lib.types.path;
      default = "/var/lib/rancher/k3s/server/tls/server-ca.crt";
      description = "Path to the k3s cluster CA certificate, base64-encoded into the generated kubeconfig.";
    };

    port = lib.mkOption {
      type = lib.types.port;
      default = 8419;
      description = "Loopback HTTP port passed to the server with `--port`.";
    };

    readOnly = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Pass `--read-only` to the server, registering only read-only tools.";
    };

    maskSecrets = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Pass `--mask-secrets=true` or `--mask-secrets=false` to the server.";
    };

    kubeconfigPath = lib.mkOption {
      type = lib.types.str;
      readOnly = true;
      default = "/run/${cfg.unitName}-kubeconfig/kubeconfig";
      defaultText = lib.literalExpression ''"/run/\${config.nixk3s.fluxMcp.unitName}-kubeconfig/kubeconfig"'';
      description = "Path of the kubeconfig rendered by the `<unitName>-kubeconfig` unit and loaded by the server unit as a credential.";
    };
  };

  config = lib.mkIf cfg.enable {
    assertions = [
      {
        assertion = cfg.unitName != "";
        message = "nixk3s.fluxMcp.unitName must not be empty.";
      }
      {
        assertion = cfg.namespace != "";
        message = "nixk3s.fluxMcp.namespace must not be empty.";
      }
      {
        assertion = cfg.serviceAccount != "";
        message = "nixk3s.fluxMcp.serviceAccount must not be empty.";
      }
      {
        assertion = cfg.tokenSecretName != "";
        message = "nixk3s.fluxMcp.tokenSecretName must not be empty.";
      }
      {
        assertion = cfg.contextName != "";
        message = "nixk3s.fluxMcp.contextName must not be empty.";
      }
      {
        assertion = cfg.apiServer != "";
        message = "nixk3s.fluxMcp.apiServer must not be empty.";
      }
    ];

    systemd.services."${cfg.unitName}-kubeconfig" = {
      description = "Kubeconfig of the Flux MCP server (token of ${cfg.namespace}/${cfg.serviceAccount})";
      wantedBy = [ "multi-user.target" ];
      after = [ "k3s.service" ];
      serviceConfig = {
        Type = "exec";
        RemainAfterExit = true;
        RuntimeDirectory = "${cfg.unitName}-kubeconfig";
        RuntimeDirectoryMode = "0700";
        Restart = "on-failure";
        RestartSec = "30s";
        ExecStart = kubeconfigScript;
      };
    };

    systemd.services.${cfg.unitName} = {
      description = "Flux MCP server (Streamable HTTP on 127.0.0.1:${toString cfg.port})";
      requires = [ "${cfg.unitName}-kubeconfig.service" ];
      after = [ "${cfg.unitName}-kubeconfig.service" ];
      partOf = [ "${cfg.unitName}-kubeconfig.service" ];
      unitConfig.ConditionPathExists = cfg.kubeconfigPath;
      environment = {
        HOME = "%t/${cfg.unitName}";
        KUBECONFIG = "%d/kubeconfig";
      };
      serviceConfig = {
        DynamicUser = true;
        RuntimeDirectory = cfg.unitName;
        RuntimeDirectoryMode = "0700";
        LoadCredential = "kubeconfig:${cfg.kubeconfigPath}";
        ExecStart = "${lib.getExe cfg.package} serve${lib.optionalString cfg.readOnly " --read-only"} --mask-secrets=${lib.boolToString cfg.maskSecrets} --transport http --port ${toString cfg.port} --kubeconfig %d/kubeconfig";
        Restart = "always";
        RestartSec = "30s";
        IPAddressAllow = [ "localhost" ];
        IPAddressDeny = [ "any" ];
        RestrictAddressFamilies = [
          "AF_INET"
          "AF_INET6"
          "AF_UNIX"
        ];
        NoNewPrivileges = true;
      };
    };
  };
}
