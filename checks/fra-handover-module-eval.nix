# SPDX-License-Identifier: MIT OR Apache-2.0
{
  pkgs,
  lib,
  system,
  fraHandoverModule,
}:

let
  stubPkg = pkgs.writeShellScriptBin "fra-handover" "exit 0";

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
        fraHandoverModule
        baseStub
        extraModule
      ];
    };

  disabled = evalSystem {
    nixk3s.fraHandover.enable = false;
  };

  enabled = evalSystem {
    nixk3s.fraHandover = {
      enable = true;
      package = stubPkg;
      extraEnv = [ "EXAMPLE_FLAG=1" ];
    };
  };

  emptyImageName = evalSystem {
    nixk3s.fraHandover = {
      enable = true;
      package = stubPkg;
      imageName = "";
    };
  };

  emptyUser = evalSystem {
    nixk3s.fraHandover = {
      enable = true;
      package = stubPkg;
      user = "";
    };
  };

  enabledImage = enabled.config.nixk3s.fraHandover.image;
  enabledK3sImages = enabled.config.services.k3s.images;
  firstK3sImage = builtins.head enabledK3sImages;

  hasFailedAssertion =
    sys: needle: lib.any (a: (!a.assertion) && lib.hasInfix needle a.message) sys.config.assertions;
in
assert disabled.config.services.k3s.images == [ ];
assert builtins.unsafeDiscardStringContext disabled.config.system.build.toplevel.drvPath != "";
assert builtins.length enabledK3sImages == 1;
assert firstK3sImage.imageName == "corbet/fra-handover";
assert enabledImage.imageName == "corbet/fra-handover";
assert enabledImage.imageTag != "";
assert firstK3sImage.imageTag == enabledImage.imageTag;
assert builtins.unsafeDiscardStringContext enabledImage.drvPath != "";
assert builtins.unsafeDiscardStringContext enabled.config.system.build.toplevel.drvPath != "";
assert hasFailedAssertion emptyImageName "nixk3s.fraHandover.imageName";
assert hasFailedAssertion emptyUser "nixk3s.fraHandover.user";
pkgs.runCommand "nixk3s-fra-handover-module-eval"
  {
    nativeBuildInputs = [
      pkgs.gnutar
      pkgs.gzip
      pkgs.jq
    ];
    image = enabledImage;
    expectedRepoTag = "${enabledImage.imageName}:${enabledImage.imageTag}";
    expectedEntrypoint = lib.getExe stubPkg;
    expectedCertEnv = "SSL_CERT_FILE=${pkgs.cacert}/etc/ssl/certs/ca-bundle.crt";
    expectedExtraEnv = "EXAMPLE_FLAG=1";
  }
  ''
    set -euo pipefail

    manifest=$(tar -xOf "$image" manifest.json)
    actualRepoTag=$(printf '%s' "$manifest" | jq -r '.[0].RepoTags[0]')
    test "$actualRepoTag" = "$expectedRepoTag"

    configFile=$(printf '%s' "$manifest" | jq -r '.[0].Config')
    test -n "$configFile"
    test "$configFile" != "null"

    imgConfig=$(tar -xOf "$image" "$configFile")
    printf '%s' "$imgConfig" | jq -e \
      --arg ep "$expectedEntrypoint" \
      --arg cert "$expectedCertEnv" \
      --arg extra "$expectedExtraEnv" \
      '
        .config.Entrypoint == [$ep]
        and .config.User == "65534:65534"
        and (.config.Env | index($cert)) != null
        and (.config.Env | index($extra)) != null
      ' > /dev/null

    printf 'ok: %s\n' "$expectedRepoTag" > "$out"
  ''
