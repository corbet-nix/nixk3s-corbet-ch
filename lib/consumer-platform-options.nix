# SPDX-License-Identifier: MIT OR Apache-2.0
# Plain constructor arguments preserve the consumer module fixed point.
{
  platform,
  rootSpecs,
  anyRootUsesCommonOption,
  workloads,
  rootOption,
  lib,
  options,
  namespace,
  roots,
  platformOption,
  publishPlatformOptions,
  platformOf,
  extraPlatformOptions,
  extraNamespaceOptions,
}:
let
  reservedRootNames = [
    platformOption
    "clusterSlots"
    "renderedByGrammar"
    "renderedDirectly"
    "notRendered"
  ];
  collidingRootNames = lib.intersectLists reservedRootNames (lib.attrNames rootSpecs);
  builtInPlatformOptionNames = [
    "project"
    "origin"
  ]
  ++ lib.optional (anyRootUsesCommonOption "namespace") "namespace";
  extraPlatformCollisions = lib.intersectLists builtInPlatformOptionNames (
    lib.attrNames extraPlatformOptions
  );
  checkedExtraPlatformOptions =
    if extraPlatformCollisions != [ ] then
      throw (
        "mkConsumerModule: extraPlatformOptions collide with built-in options: "
        + lib.concatStringsSep ", " extraPlatformCollisions
      )
    else
      extraPlatformOptions;
  checkedPublishPlatformOptions =
    if !lib.isBool publishPlatformOptions then
      throw "mkConsumerModule: publishPlatformOptions must be a boolean"
    else if !publishPlatformOptions && platformOf == null then
      throw "mkConsumerModule: platformOf is required when publishPlatformOptions is false"
    else if !publishPlatformOptions && extraPlatformOptions != { } then
      throw "mkConsumerModule: extraPlatformOptions require published platform options"
    else
      publishPlatformOptions;
  extraNamespaceCollisions = lib.intersectLists (reservedRootNames ++ lib.attrNames rootSpecs) (
    lib.attrNames extraNamespaceOptions
  );
  checkedExtraNamespaceOptions =
    if extraNamespaceCollisions != [ ] then
      throw (
        "mkConsumerModule: extraNamespaceOptions collide with built-ins or roots: "
        + lib.concatStringsSep ", " extraNamespaceCollisions
      )
    else
      extraNamespaceOptions;
  rootOptionDeclarations =
    if collidingRootNames != [ ] then
      throw (
        "mkConsumerModule: roots use reserved names: " + lib.concatStringsSep ", " collidingRootNames
      )
    else
      lib.mapAttrs rootOption rootSpecs;
  builtInPlatformOptions =
    (lib.optionalAttrs (anyRootUsesCommonOption "namespace") {
      namespace = lib.mkOption {
        type = lib.types.str;
        description = ''
          The namespace workloads land in unless one says otherwise.

          DEFAULTED NOWHERE, deliberately. A default here could only be this repository's own name,
          which is a guess at a cluster's layout dressed up as a value -- and a workload that lands
          in a namespace nobody chose is one somebody has to go looking for. A cluster fact: this
          repository knows what its software IS and never where anybody puts it.
        '';
      };
    })
    // {
      project = lib.mkOption {
        type = lib.types.str;
        description = ''
          The delivery project workloads belong to unless one says otherwise. Named by the
          consumer's tenancy layer, which this repository cannot see -- so, like `namespace`, it is
          defaulted nowhere rather than guessed.
        '';
      };

      origin = lib.mkOption {
        type = lib.types.nullOr lib.types.str;
        default = null;
        description = ''
          WHICH DECLARING MODULE SET these workloads come from, as the band model underneath reads
          it — in practice the repository whose modules declare them. Setting it is what turns a
          slot from a number checked only for collisions into one checked against the RANGE its
          origin is allowed to draw from.

          Null by default because the band model is the consumer's: a repository that named its
          own band would be asserting a fleet's addressing policy from outside the fleet.
        '';
      };
    };
  platformOptionDeclarations = lib.optionalAttrs checkedPublishPlatformOptions {
    ${platformOption} = builtInPlatformOptions // checkedExtraPlatformOptions;
  };
in
{
  inherit checkedExtraNamespaceOptions rootOptionDeclarations platformOptionDeclarations;
}
