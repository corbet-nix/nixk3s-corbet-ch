# SPDX-License-Identifier: MIT OR Apache-2.0
{
  lib,
  config,
  options,
}:
let
  cfg = config.nixk3s.cockpit;
  sourceCatalogue = (import ../../lib/cockpit.nix { }).faces;

  # The catalogue's public spelling stays `path`. The common renderer calls the same fact
  # `mountPath`, so adapt it only in the private record handed to the factory.
  catalogue = lib.mapAttrs (
    _: face:
    face
    // {
      state = lib.mapAttrs (_: state: state // { mountPath = state.path; }) face.state;
    }
  ) sourceCatalogue;

  surfacesOf =
    workloads:
    map (x: {
      inherit (x) name;
      s = x.w;
      face = x.entry;
    }) workloads;

  # THE BAND MODEL IS A SIBLING, not a dependency. Its terms (`origin`, `slot`) are options it adds
  # to the grammar's apps, so defining them into a render that does not compose it is an eval error
  # about an option that does not exist. Detected rather than assumed, so a surface that claims a
  # position without it gets a sentence naming the missing module instead.
  addressingComposed = lib.hasAttrByPath [ "nixk3s" "addressing" "reservations" ] options;

  # The uid the image drops to, in the spelling the image reads it in. The names are knowledge; the
  # numbers are the consumer's, and they only exist here as two integers on their way into an
  # environment.
  identityEnvOf =
    face: s:
    lib.optionalAttrs (face.dropsPrivilegesVia != null && s.posixIdentity != null) {
      ${face.dropsPrivilegesVia.user} = toString s.posixIdentity.uid;
      ${face.dropsPrivilegesVia.group} = toString s.posixIdentity.gid;
    };

  # Secrets named, never carried, and consumed by named key: a `secretKeyRef` reaches the container
  # without the value passing through Nix or the rendered tree.
  secretsOf = s: lib.mapAttrs (_: sec: { inherit (sec) env; }) s.secrets;

  # Which variables a declaration is not allowed to set, and why each is on the list: the ones that
  # describe the container's own insides, and the ones that carry the identity the declaration
  # states as two numbers instead.
  reservedEnvOf =
    face:
    lib.attrNames face.env
    ++ lib.optionals (face.dropsPrivilegesVia != null) [
      face.dropsPrivilegesVia.user
      face.dropsPrivilegesVia.group
    ];

  secretEnvNamesOf = s: lib.concatMap (sec: lib.attrNames sec.env) (lib.attrValues s.secrets);

  extendApp =
    {
      entry,
      w,
      app,
      platform,
      ...
    }:
    removeAttrs app [
      "origin"
      "slot"
    ]
    // {
      inherit (entry) identity security;
      secrets = secretsOf w;
      env = entry.env // identityEnvOf entry w // w.env;
    }
    // lib.optionalAttrs (w.slot != null && addressingComposed) {
      inherit (platform) origin;
      inherit (w) slot;
    };

  ## ---------------------------------------------------------------------
  ## Assertions
  ## ---------------------------------------------------------------------

in
{
  inherit
    cfg
    catalogue
    surfacesOf
    addressingComposed
    reservedEnvOf
    secretEnvNamesOf
    extendApp
    ;
}
