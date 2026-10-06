# SPDX-License-Identifier: MIT OR Apache-2.0
{
  cfg,
  platform,
  tenancy,
  durable,
  portType,
  stateType,
  secretType,
  containerSecurityOptions,
  probeOptions,
  resourceOptions,
  companionType,
  initType,
  lib,
  config,
}:
let
  appType = lib.types.submodule (
    { name, config, ... }: {
      options =
        (import ./app-base-options.nix {
          inherit
            cfg
            platform
            tenancy
            portType
            companionType
            initType
            lib
            config
            name
            ;
        })
        // (import ./app-policy-options.nix {
          inherit
            durable
            containerSecurityOptions
            lib
            config
            name
            ;
        })
        // (import ./app-state-options.nix {
          inherit
            durable
            stateType
            secretType
            probeOptions
            resourceOptions
            lib
            config
            name
            ;
        });
    }
  );

  ## ---------------------------------------------------------------------
  ## Rendering
  ## ---------------------------------------------------------------------

  # Env from three sources, merged into one attrset keyed by variable name:
  # plain values, the identity's own spelling, and per-key secret references.
  # Collisions are rejected rather than resolved, so the merge order carries no
  # meaning.
in
{
  inherit appType;
}
