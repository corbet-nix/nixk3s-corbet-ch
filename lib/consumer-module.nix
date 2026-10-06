# SPDX-License-Identifier: MIT OR Apache-2.0
{
  checkedOptionPath,
  platform,
  addressingIsDefined,
  allWorkloads,
  workloads,
  manifestWorkloads,
  referenceWorkloads,
  nonGrammarSlotWorkloads,
  addressingAvailabilityAssertions,
  renderNameOf,
  mkApp,
  mkManifestApplication,
  stateAssertions,
  probeAssertions,
  credentialAssertions,
  imageAssertions,
  idleAssertions,
  idleWarnings,
  requiresAssertions,
  nestingAssertions,
  nestingWarnings,
  identityAssertions,
  containerAssertions,
  volumeNameAssertions,
  authAssertions,
  authWarnings,
  replicaAssertions,
  publicUrlAssertions,
  anchorAssertions,
  slotAssertions,
  dispatchAssertions,
  declarationNameAssertions,
  renderNameAssertions,
  applicationKeyAssertions,
  rootAssertions,
  rootWarnings,
  dispatchWarnings,
  builtinWarnings,
  checkedExtraNamespaceOptions,
  rootOptionDeclarations,
  platformOptionDeclarations,
  options,
  config,
  lib,
  namespace,
  root,
  extraAssertions,
  extraWarnings,
  extraConfig,
}:

{
  options = lib.setAttrByPath checkedOptionPath (
    platformOptionDeclarations
    // {

      clusterSlots = lib.mkOption {
        type = lib.types.attrsOf lib.types.ints.unsigned;
        readOnly = true;
        default = lib.listToAttrs (
          map (x: lib.nameValuePair x.name x.w.slot) (lib.filter (x: (x.w.slot or null) != null) allWorkloads)
        );
        defaultText = lib.literalExpression "every declared workload that claims a slot";
        description = ''
          workload -> the position it claims, for every workload here that claims one. Nothing is
          rendered from it: what an address looks like is the consumer's business, and this is what
          the consumer reads to build one.
        '';
      };

      renderedByGrammar = lib.mkOption {
        type = lib.types.listOf lib.types.str;
        readOnly = true;
        default = lib.sort (a: b: a < b) (map (x: x.name) workloads);
        defaultText = lib.literalExpression "every enabled entry dispatched to `app`";
        description = "Declarations rendered in full through the nixk3s app grammar.";
      };

      renderedDirectly = lib.mkOption {
        type = lib.types.listOf lib.types.str;
        readOnly = true;
        default = lib.sort (a: b: a < b) (
          map (x: x.name) (lib.filter (x: x.spec.manifestsOf x != [ ]) manifestWorkloads)
        );
        defaultText = lib.literalExpression "every enabled `manifest` entry carrying at least one object";
        description = "Declarations delivered as opaque manifests rather than through the app grammar.";
      };

      notRendered = lib.mkOption {
        type = lib.types.listOf lib.types.str;
        readOnly = true;
        default = lib.sort (a: b: a < b) (map (x: x.name) referenceWorkloads);
        defaultText = lib.literalExpression "every enabled entry dispatched to `reference`";
        description = "Declarations that deliberately render no object, but remain available to interlocks.";
      };
    }
    // rootOptionDeclarations
    // checkedExtraNamespaceOptions
  );

  config = lib.mkMerge [
    {
      nixk3s.apps = lib.listToAttrs (map (x: lib.nameValuePair x.name (mkApp x)) workloads);

      applications = lib.listToAttrs (
        map (x: lib.nameValuePair (renderNameOf x) (mkManifestApplication x)) (
          lib.filter (x: x.spec.manifestsOf x != [ ]) manifestWorkloads
        )
      );

      # `nixidy.assertions`, not the module system's own `assertions`: this renders into a nixidy
      # environment, which has no NixOS-style assertion plumbing and would refuse the bare name.
      nixidy.assertions =
        stateAssertions
        ++ probeAssertions
        ++ credentialAssertions
        ++ imageAssertions
        ++ idleAssertions
        ++ replicaAssertions
        ++ containerAssertions
        ++ volumeNameAssertions
        ++ authAssertions
        ++ nestingAssertions
        ++ identityAssertions
        ++ requiresAssertions
        ++ publicUrlAssertions
        ++ anchorAssertions
        ++ slotAssertions
        ++ addressingAvailabilityAssertions
        ++ dispatchAssertions
        ++ declarationNameAssertions
        ++ renderNameAssertions
        ++ applicationKeyAssertions
        ++ rootAssertions
        ++ extraAssertions allWorkloads;

      nixidy.warnings =
        builtinWarnings
        ++ nestingWarnings
        ++ idleWarnings
        ++ authWarnings
        ++ dispatchWarnings
        ++ rootWarnings
        ++ extraWarnings allWorkloads;
    }
    # Addressing counts occupancy from grammar apps automatically. A manifest or reference lives
    # below that grammar and would otherwise advertise its real slot as free. Emit reservations
    # only when the consumer has opted into the addressing vocabulary by naming an origin -- the
    # same condition under which grammar apps receive `origin` and `slot` above.
    (lib.optionalAttrs addressingIsDefined {
      nixk3s.addressing.reservations =
        lib.mkIf (platform.origin != null && nonGrammarSlotWorkloads != [ ])
          (
            lib.listToAttrs (
              map (
                x:
                lib.nameValuePair x.name {
                  slot = x.w.slot;
                  origin = platform.origin;
                  note = "${x.root}.${x.name}, delivered as ${x.kind} by ${namespace}";
                }
              ) nonGrammarSlotWorkloads
            )
          );
    })
    (extraConfig allWorkloads)
  ];
}
