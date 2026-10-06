# SPDX-License-Identifier: MIT OR Apache-2.0
{
  description = "nixk3s - bare-metal k3s on NixOS with a declarative nixidy + Argo CD GitOps spine";

  inputs = {
    # Used by `checks` (real nixidy renders + NixOS composition) and `formatter`.
    # The modules themselves take `pkgs`/`lib` from the consuming evaluation.
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";

    # nixidy renders the tenancy module to Argo CD manifests. A real input, not
    # just a name in the description: without it there is no module system to
    # evaluate tenancy against, and `nix flake check` passes by checking nothing.
    nixidy = {
      url = "github:arnarg/nixidy";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs = args: import ./outputs.nix args;
}
