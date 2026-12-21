# SPDX-License-Identifier: MIT OR Apache-2.0
# Portable NixOS / system-manager modules emit top-level `assertions`, whereas
# nixidy evaluates `nixidy.assertions`. This bridge forwards top-level
# `assertions` into `nixidy.assertions` so shared modules keep their checks
# live when evaluated inside a nixidy environment.
{ config, lib, ... }:
{
  options.assertions = lib.mkOption {
    type = lib.types.listOf (
      lib.types.submodule {
        options = {
          assertion = lib.mkOption { type = lib.types.bool; };
          message = lib.mkOption { type = lib.types.str; };
        };
      }
    );
    default = [ ];
    description = ''
      NixOS-style assertions forwarded into `nixidy.assertions` so portable
      modules shared between NixOS, system-manager, and nixidy keep their
      validation checks active during manifest rendering.
    '';
  };

  config.nixidy.assertions = config.assertions;
}
