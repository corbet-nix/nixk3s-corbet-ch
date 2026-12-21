# SPDX-License-Identifier: MIT OR Apache-2.0
{
  pkgs,
  lib,
  system,
  fluxMcpModule,
}:

let
  stubMcp = pkgs.writeShellScriptBin "flux-operator-mcp" ''
    exit 0
  '';

  baseStub = {
    fileSystems."/" = {
      device = "nodev";
      fsType = "tmpfs";
    };
    boot.loader.grub = {
      enable = true;
      devices = [ "nodev" ];
    };
    networking.hostName = "example-node";
    system.stateVersion = "25.05";
  };

  evalSystem =
    extraModule:
    lib.nixosSystem {
      inherit system;
      modules = [
        fluxMcpModule
        baseStub
        extraModule
      ];
    };

  disabled = evalSystem {
    nixk3s.fluxMcp.enable = false;
  };

  enabledDefaults = evalSystem {
    nixk3s.fluxMcp = {
      enable = true;
      package = stubMcp;
    };
  };

  enabledCustom = evalSystem {
    nixk3s.fluxMcp = {
      enable = true;
      package = stubMcp;
      unitName = "gitops-mcp";
      namespace = "gitops";
      serviceAccount = "reader";
      contextName = "home";
      port = 9419;
      readOnly = false;
      maskSecrets = false;
    };
  };

  emptyUnitName = evalSystem {
    nixk3s.fluxMcp = {
      enable = true;
      package = stubMcp;
      unitName = "";
    };
  };

  emptyNamespace = evalSystem {
    nixk3s.fluxMcp = {
      enable = true;
      package = stubMcp;
      namespace = "";
    };
  };

  emptyServiceAccount = evalSystem {
    nixk3s.fluxMcp = {
      enable = true;
      package = stubMcp;
      serviceAccount = "";
    };
  };

  emptyApiServer = evalSystem {
    nixk3s.fluxMcp = {
      enable = true;
      package = stubMcp;
      apiServer = "";
    };
  };

  hasFailedAssertion =
    sys: needle: lib.any (a: (!a.assertion) && lib.hasInfix needle a.message) sys.config.assertions;

  defaultsKubeconfig = enabledDefaults.config.systemd.services.flux-mcp-kubeconfig;
  defaultsServer = enabledDefaults.config.systemd.services.flux-mcp;
  customExecStart = enabledCustom.config.systemd.services.gitops-mcp.serviceConfig.ExecStart;
  customKubeconfigScript =
    enabledCustom.config.systemd.services.gitops-mcp-kubeconfig.serviceConfig.ExecStart;
in
assert !(disabled.config.systemd.services ? flux-mcp);
assert !(disabled.config.systemd.services ? flux-mcp-kubeconfig);
assert defaultsKubeconfig.serviceConfig.Type == "exec";
assert defaultsKubeconfig.serviceConfig.RemainAfterExit == true;
assert defaultsKubeconfig.serviceConfig.RuntimeDirectoryMode == "0700";
assert defaultsKubeconfig.after == [ "k3s.service" ];
assert defaultsServer.unitConfig.ConditionPathExists == "/run/flux-mcp-kubeconfig/kubeconfig";
assert defaultsServer.serviceConfig.DynamicUser == true;
assert
  defaultsServer.serviceConfig.LoadCredential == "kubeconfig:/run/flux-mcp-kubeconfig/kubeconfig";
assert defaultsServer.serviceConfig.IPAddressAllow == [ "localhost" ];
assert defaultsServer.serviceConfig.IPAddressDeny == [ "any" ];
assert defaultsServer.serviceConfig.NoNewPrivileges == true;
assert lib.hasInfix "--read-only" defaultsServer.serviceConfig.ExecStart;
assert lib.hasInfix "--mask-secrets=true" defaultsServer.serviceConfig.ExecStart;
assert lib.hasInfix "--transport http" defaultsServer.serviceConfig.ExecStart;
assert lib.hasInfix "--port 8419" defaultsServer.serviceConfig.ExecStart;
assert lib.hasInfix "--kubeconfig %d/kubeconfig" defaultsServer.serviceConfig.ExecStart;
assert
  enabledDefaults.config.nixk3s.fluxMcp.kubeconfigPath == "/run/flux-mcp-kubeconfig/kubeconfig";
assert enabledCustom.config.systemd.services ? gitops-mcp;
assert enabledCustom.config.systemd.services ? gitops-mcp-kubeconfig;
assert enabledCustom.config.nixk3s.fluxMcp.tokenSecretName == "reader-token";
assert !(lib.hasInfix "--read-only" customExecStart);
assert lib.hasInfix "--mask-secrets=false" customExecStart;
assert lib.hasInfix "--port 9419" customExecStart;
assert hasFailedAssertion emptyUnitName "nixk3s.fluxMcp.unitName";
assert hasFailedAssertion emptyNamespace "nixk3s.fluxMcp.namespace";
assert hasFailedAssertion emptyServiceAccount "nixk3s.fluxMcp.serviceAccount";
assert hasFailedAssertion emptyApiServer "nixk3s.fluxMcp.apiServer";
pkgs.runCommand "nixk3s-flux-mcp-module-eval"
  {
    customKubeconfig = customKubeconfigScript;
  }
  ''
    set -eu
    grep -qF 'secret/reader-token' "$customKubeconfig"
    grep -qF 'current-context: home' "$customKubeconfig"
    grep -qF 'systemctl start --no-block' "$customKubeconfig"
    printf 'ok\n' > "$out"
  ''
