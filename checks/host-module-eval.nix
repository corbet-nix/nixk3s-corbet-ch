# SPDX-License-Identifier: MIT OR Apache-2.0
{
  pkgs,
  lib,
  system,
  k3sHostModule,
}:

let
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
        k3sHostModule
        baseStub
        extraModule
      ];
    };

  stubImgA = pkgs.writeText "stub-image-a.tar" "stub image a\n";
  stubImgB = pkgs.writeText "stub-image-b.tar" "stub image b\n";

  nc = builtins.unsafeDiscardStringContext;

  defaultEnabled = evalSystem {
    nixk3s.host.enable = true;
  };

  withSwap = evalSystem {
    nixk3s.host = {
      enable = true;
      memorySwap = "LimitedSwap";
    };
  };

  withImportNoImages = evalSystem {
    nixk3s.host = {
      enable = true;
      importImagesOnSwitch.enable = true;
    };
  };

  withImportAndPostUnit = evalSystem {
    nixk3s.host = {
      enable = true;
      airgapImages = [
        stubImgA
        stubImgB
      ];
      importImagesOnSwitch = {
        enable = true;
        postImportUnit = "k3s-image-prune.service";
      };
    };
  };

  withExternalImages = evalSystem {
    nixk3s.host = {
      enable = true;
      importImagesOnSwitch.enable = true;
    };
    services.k3s.images = [ stubImgB ];
  };

  badDropInName = evalSystem {
    nixk3s.host = {
      enable = true;
      memorySwap = "LimitedSwap";
      memorySwapDropInName = "sub/bad.conf";
    };
  };

  emptyPostUnit = evalSystem {
    nixk3s.host = {
      enable = true;
      importImagesOnSwitch = {
        enable = true;
        postImportUnit = "";
      };
    };
  };

  hasFailedAssertion =
    sys: needle: lib.any (a: (!a.assertion) && lib.hasInfix needle a.message) sys.config.assertions;

  swapDirRule = "d /var/lib/rancher/k3s/agent/etc/kubelet.conf.d 0700 root root -";
  swapFileRule = "f+ /var/lib/rancher/k3s/agent/etc/kubelet.conf.d/10-nixk3s-memory-swap.conf 0600 root root - apiVersion: kubelet.config.k8s.io/v1beta1\\nkind: KubeletConfiguration\\nmemorySwap:\\n  swapBehavior: LimitedSwap\\n";

  importUnit = withImportAndPostUnit.config.systemd.services.k3s-agent-images-import;
  importScript = nc importUnit.script;
  expectedImages = map (i: nc (toString i)) [
    stubImgA
    stubImgB
  ];
in
assert !(lib.any (r: lib.hasInfix "kubelet.conf.d" r) defaultEnabled.config.systemd.tmpfiles.rules);
assert !(defaultEnabled.config.systemd.services ? k3s-agent-images-import);
assert lib.elem swapDirRule withSwap.config.systemd.tmpfiles.rules;
assert lib.elem swapFileRule withSwap.config.systemd.tmpfiles.rules;
assert !(withImportNoImages.config.systemd.services ? k3s-agent-images-import);
assert withImportNoImages.config.services.k3s.images == [ ];
assert withImportAndPostUnit.config.systemd.services ? k3s-agent-images-import;
assert importUnit.after == [ "k3s.service" ];
assert importUnit.serviceConfig.Nice == 19;
assert importUnit.serviceConfig.CPUSchedulingPolicy == "idle";
assert importUnit.serviceConfig.IOSchedulingClass == "idle";
assert (map nc importUnit.restartTriggers) == expectedImages;
assert lib.hasInfix "images import" importScript;
assert lib.hasInfix (nc (toString stubImgA)) importScript;
assert lib.hasInfix (nc (toString stubImgB)) importScript;
assert lib.hasInfix "systemctl --no-block restart" importScript;
assert lib.hasInfix "k3s-image-prune.service" importScript;
assert !(lib.hasInfix "restart k3s.service" importScript);
assert withExternalImages.config.systemd.services ? k3s-agent-images-import;
assert lib.hasInfix (nc (toString stubImgB)) (
  nc withExternalImages.config.systemd.services.k3s-agent-images-import.script
);
assert hasFailedAssertion badDropInName "nixk3s.host.memorySwapDropInName";
assert hasFailedAssertion emptyPostUnit "nixk3s.host.importImagesOnSwitch.postImportUnit";
pkgs.runCommand "nixk3s-host-module-eval" { } ''
  printf 'ok\n' > "$out"
''
