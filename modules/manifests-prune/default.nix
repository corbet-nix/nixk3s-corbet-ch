# SPDX-License-Identifier: MIT OR Apache-2.0
{
  config,
  lib,
  pkgs,
  options,
  ...
}:

let
  cfg = config.nixk3s.manifestsPrune;
  dir = cfg.manifestsDir;
  directChild = p: lib.hasPrefix "${dir}/" p && !(lib.hasInfix "/" (lib.removePrefix "${dir}/" p));
  unquote = w: lib.removePrefix "'" (lib.removeSuffix "'" w);
  fromSettings = lib.concatMap (s: lib.filter (p: directChild p && s.${p} != { }) (lib.attrNames s)) (
    lib.attrValues config.systemd.tmpfiles.settings
  );
  ruleFields = r: lib.filter (w: builtins.isString w && w != "") (builtins.split "[[:space:]]+" r);
  fromRules = lib.concatMap (
    r:
    let
      w = ruleFields r;
      p = unquote (lib.elemAt w 1);
    in
    lib.optional (lib.length w >= 2 && directChild p) p
  ) config.systemd.tmpfiles.rules;
  fromSops = lib.optionals (options ? sops) (
    lib.filter directChild (
      map (t: t.path) (lib.attrValues (config.sops.templates or { }))
      ++ map (s: s.path) (lib.attrValues (config.sops.secrets or { }))
    )
  );
  declared = lib.sort lib.lessThan (
    lib.unique (map baseNameOf (fromSettings ++ fromRules ++ fromSops))
  );
  declaredFile = pkgs.writeText "k3s-declared-manifests" (
    lib.concatMapStrings (n: n + "\n") declared
  );
  prune = pkgs.writeShellScript "k3s-manifests-prune" ''
    set -eu
    dir=${lib.escapeShellArg dir}
    [ -d "$dir" ] || exit 0
    for f in "$dir"/* "$dir"/.[!.]* "$dir"/..?*; do
      [ -L "$f" ] || continue
      name=''${f##*/}
      if ! ${pkgs.gnugrep}/bin/grep -Fxq -- "$name" ${declaredFile}; then
        echo "k3s-manifests-prune: removing undeclared add-on link $name -> $(${pkgs.coreutils}/bin/readlink -- "$f")"
        ${pkgs.coreutils}/bin/rm -f -- "$f"
      fi
    done
  '';
in
{
  options.nixk3s.manifestsPrune = {
    enable = lib.mkEnableOption "removal of undeclared k3s add-on links";

    manifestsDir = lib.mkOption {
      type = lib.types.str;
      default = "/var/lib/rancher/k3s/server/manifests";
      description = "The k3s auto-deploy manifests directory whose undeclared symlinks are removed.";
    };

    declared = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      readOnly = true;
      default = declared;
      defaultText = lib.literalExpression "computed list of declared manifest file names";
      description = "The add-on file names this configuration declares in the manifests directory; the unit keeps exactly these symlink names and removes every other symlink directly in that directory.";
    };
  };

  config = lib.mkIf cfg.enable {
    assertions = [
      {
        assertion =
          cfg.manifestsDir != ""
          && lib.hasPrefix "/" cfg.manifestsDir
          && !(lib.hasSuffix "/" cfg.manifestsDir);
        message = "nixk3s.manifestsPrune.manifestsDir must be an absolute path without a trailing slash.";
      }
    ];

    systemd.services.k3s-manifests-prune = {
      description = "Remove k3s add-on links that are no longer declared";
      wantedBy = [ "multi-user.target" ];
      before = [ "k3s.service" ];
      after = [
        "systemd-tmpfiles-setup.service"
        "systemd-tmpfiles-resetup.service"
      ];
      unitConfig.RequiresMountsFor = [ dir ];
      serviceConfig = {
        Type = "oneshot";
        RemainAfterExit = true;
        ExecStart = prune;
      };
    };
  };
}
