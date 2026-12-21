# SPDX-License-Identifier: MIT OR Apache-2.0
# Proves the nixos-assertions bridge in both directions: portable modules
# that emit top-level `assertions` keep their checks live inside nixidy,
# which evaluates `nixidy.assertions` instead. An empty environment has no
# assertions, two passing entries are forwarded and render cleanly, and a
# forwarded false assertion both appears in `nixidy.assertions` and stops
# the render.
{
  pkgs,
  lib,
  nixidy,
  nixosAssertionsModule,
}:

let
  mkEnv =
    extraModules:
    nixidy.lib.mkEnv {
      inherit pkgs;
      modules = [ nixosAssertionsModule ] ++ extraModules;
    };

  empty = mkEnv [ ];

  passing = mkEnv [
    {
      assertions = [
        {
          assertion = true;
          message = "ok-a";
        }
      ];
    }
    {
      assertions = [
        {
          assertion = true;
          message = "ok-b";
        }
      ];
    }
  ];

  failing = mkEnv [
    {
      assertions = [
        {
          assertion = false;
          message = "synthetic bridge failure";
        }
      ];
    }
  ];

  checks = [
    (empty.config.assertions == [ ])
    (!(lib.any (a: !a.assertion) empty.config.nixidy.assertions))
    (lib.any (a: a.assertion && a.message == "ok-a") passing.config.nixidy.assertions)
    (lib.any (a: a.assertion && a.message == "ok-b") passing.config.nixidy.assertions)
    (builtins.unsafeDiscardStringContext passing.environmentPackage.drvPath != "")
    (lib.any (
      a: !a.assertion && a.message == "synthetic bridge failure"
    ) failing.config.nixidy.assertions)
    (!(builtins.tryEval (builtins.seq failing.environmentPackage.drvPath true)).success)
  ];

  ok = lib.all (x: x) checks;
in
if ok then
  pkgs.runCommand "nixk3s-nixos-assertions-eval" { } ''
    printf 'ok\n' > $out
  ''
else
  throw "nixos-assertions-eval: bridge check failed"
