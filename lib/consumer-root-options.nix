# SPDX-License-Identifier: MIT OR Apache-2.0
# Plain constructor arguments preserve the consumer module fixed point.
{
  cfg,
  platform,
  workloadDefaults,
  selectionOf,
  entryOf,
  commonOptions,
  lib,
  config,
  options,
  namespace,
  catalogue,
  root,
  selector,
  extraOptions,
}:
let
  optionsForRoot =
    spec:
    let
      all = lib.attrNames commonOptions;
      enabled =
        if spec.enabledOptions != null then
          spec.enabledOptions
        else
          lib.subtractLists spec.disabledOptions all;
      unknownEnabled = lib.subtractLists all enabled;
      unknownDisabled = lib.subtractLists all spec.disabledOptions;
      unknown = lib.unique (unknownEnabled ++ unknownDisabled);
      selectorCollidesWithCommon = spec.entry == null && lib.elem spec.selector all;
      extraDefinesSelector = spec.entry == null && builtins.hasAttr spec.selector spec.extraOptions;
      selectorOption = lib.optionalAttrs (spec.entry == null) {
        ${spec.selector} = lib.mkOption (
          {
            type = lib.types.enum (lib.attrNames spec.catalogue);
            description =
              if spec.selectorDescription != null then
                spec.selectorDescription
              else
                "Which entry from this root's catalogue the workload runs. Available: "
                + lib.concatStringsSep ", " (lib.attrNames spec.catalogue)
                + ".";
          }
          // lib.optionalAttrs (spec.selectorDefault != null) {
            default = spec.selectorDefault;
          }
        );
      };
    in
    if spec.enabledOptions != null && spec.disabledOptions != [ ] then
      throw "mkConsumerModule: root `${spec.rootName}` may set `enabledOptions` or `disabledOptions`, never both"
    else if selectorCollidesWithCommon then
      throw (
        "mkConsumerModule: selector `"
        + spec.selector
        + "` for root `${spec.rootName}` "
        + "collides with a common workload option; a selector must have its own distinct name"
      )
    else if extraDefinesSelector then
      throw (
        "mkConsumerModule: extraOptions for root `${spec.rootName}` define its selector `"
        + spec.selector
        + "`; selector options are owned by the catalogue root"
      )
    else if unknown != [ ] then
      throw (
        "mkConsumerModule: root `${spec.rootName}` names unknown common options: "
        + lib.concatStringsSep ", " unknown
      )
    else
      # `enable` is structural and never suppressible. A root may remove a cluster term entirely
      # (CI runners have no `slot` or `exposure`; category-routed apps have no `namespace`) by
      # leaving it out of `enabledOptions`, which makes writing it an UNKNOWN OPTION rather than a
      # value a later assertion merely dislikes.
      lib.getAttrs (lib.unique ([ "enable" ] ++ enabled)) commonOptions
      // selectorOption
      // spec.extraOptions;

  rootOption =
    rootName: spec:
    lib.mkOption (
      {
        type = lib.types.attrsOf (
          lib.types.submodule (
            submodule@{ name, ... }:
            let
              declaration = submodule.config;
              w = workloadDefaults // declaration;
              entry = entryOf spec declaration;
              selected = selectionOf spec declaration;
              base = {
                inherit
                  name
                  entry
                  selected
                  platform
                  spec
                  ;
                consumer = cfg;
                moduleConfig = config;
                inherit w declaration;
                root = rootName;
              };
              context = base // {
                kind = spec.kind base;
              };
              defaults = spec.defaults context;
              forbiddenDefaults = [ "enable" ] ++ lib.optional (spec.entry == null) spec.selector;
              checkedDefaults =
                if !(lib.isAttrs defaults) then
                  throw "mkConsumerModule: defaults for root `${rootName}` must return an attribute set"
                else
                  let
                    collisions = lib.intersectLists forbiddenDefaults (lib.attrNames defaults);
                  in
                  if collisions != [ ] then
                    throw (
                      "mkConsumerModule: defaults for root `${rootName}` may not define "
                      + lib.concatMapStringsSep ", " (n: "`${n}`") collisions
                      + "; use `enableByDefault` or `selectorDefault` for those fixed-point inputs"
                    )
                  else
                    defaults;
            in
            {
              options = optionsForRoot spec;
              config = lib.mkMerge [
                { enable = lib.mkDefault (spec.enableByDefault context); }
                (lib.mapAttrs (_: value: lib.mkDefault value) checkedDefaults)
              ];
            }
          )
        );
        default = { };
        description =
          if spec.description != null then
            spec.description
          else
            ''
              Workloads from `${rootName}`, keyed by a name of your choosing. The key is the workload's
              identity; its selected catalogue entry decides whether it renders through the app grammar,
              as opaque manifests, or as a reference that deliberately renders nothing.
            '';
      }
      // lib.optionalAttrs (spec.example != null) { inherit (spec) example; }
    );

in
{
  inherit rootOption;
}
