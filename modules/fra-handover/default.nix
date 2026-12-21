# SPDX-License-Identifier: MIT OR Apache-2.0
{
  lib,
  config,
  pkgs,
  ...
}:

let
  cfg = config.nixk3s.fraHandover;

  image = pkgs.dockerTools.buildLayeredImage {
    name = cfg.imageName;
    contents = [
      cfg.package
      pkgs.cacert
    ]
    ++ cfg.extraContents;
    config = {
      Entrypoint = [ (lib.getExe cfg.package) ];
      User = cfg.user;
      Env = [
        "SSL_CERT_FILE=${pkgs.cacert}/etc/ssl/certs/ca-bundle.crt"
      ]
      ++ cfg.extraEnv;
    };
  };
in
{
  options.nixk3s.fraHandover = {
    enable = lib.mkEnableOption "the airgap container image for the node-maintenance handover controller";

    package = lib.mkOption {
      type = lib.types.package;
      description = ''
        Prebuilt package providing the `fra-handover` executable (exposed via
        `meta.mainProgram` or `bin/fra-handover`). Required when
        `nixk3s.fraHandover.enable` is `true`.
      '';
    };

    imageName = lib.mkOption {
      type = lib.types.str;
      default = "corbet/fra-handover";
      description = ''
        Container image repository name passed to
        `pkgs.dockerTools.buildLayeredImage`. No explicit tag is set so the
        image tag is derived from its content.
      '';
    };

    user = lib.mkOption {
      type = lib.types.str;
      default = "65534:65534";
      description = ''
        Numeric user and group (`uid:gid`) set in the container image config.
      '';
    };

    extraContents = lib.mkOption {
      type = lib.types.listOf lib.types.package;
      default = [ ];
      description = ''
        Additional packages copied into the layered container image alongside
        `package` and `pkgs.cacert`.
      '';
    };

    extraEnv = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [ ];
      description = ''
        Additional `KEY=VALUE` entries appended to the container image `Env`
        after `SSL_CERT_FILE`.
      '';
    };

    image = lib.mkOption {
      type = lib.types.package;
      readOnly = true;
      internal = false;
      defaultText = lib.literalExpression "built layered container image derivation";
      description = ''
        The built `pkgs.dockerTools.buildLayeredImage` derivation exported for
        inspection (for example, reading `config.nixk3s.fraHandover.image.imageTag`).
      '';
    };
  };

  config = lib.mkIf cfg.enable {
    assertions = [
      {
        assertion = cfg.imageName != "";
        message = "nixk3s.fraHandover.imageName must not be empty.";
      }
      {
        assertion = cfg.user != "";
        message = "nixk3s.fraHandover.user must not be empty.";
      }
    ];

    nixk3s.fraHandover.image = image;
    services.k3s.images = [ image ];
  };
}
