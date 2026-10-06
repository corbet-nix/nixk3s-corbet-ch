# SPDX-License-Identifier: MIT OR Apache-2.0
#
# mkConsumerModule — the CONSUMER side of the app grammar, published once.
#
# ── WHY THIS EXISTS ────────────────────────────────────────────────────────────────────────────
#
# This repository publishes `nixk3s.apps`: a workload declares WHAT IT NEEDS and the grammar
# renders the Application, the Namespace, the Deployment and the Service. What it did NOT publish
# was any way to CONSUME that grammar from a catalogue — so every repository that owns a catalogue
# wrote its own translator, and fourteen of them now exist.
#
# They are not fourteen designs. They are one design copied fourteen times: `addressingOf` is
# byte-identical in nine of them, `imageOf` in seven, and `probesOf`/`stateOf`/`portsOf`/
# `secretsOf` appear in twelve or thirteen apiece. Copies age separately, and they did. A term
# added to the grammar reached eight of thirteen translators and stopped, because the pass that
# added it only looked at the repositories a consumer happened to compose; the other five kept a
# different name for the same option and nothing noticed for two weeks.
#
# So the divergence was never taste. It was a missed migration wave that nothing could have
# caught, because there was no single place where "the consumer surface" existed to be changed.
# This file is that place. A repository now says which catalogue it owns and what is unusual about
# it, and gets the rest — the whole declaration vocabulary, the knowledge/value split, the
# assertions and the warnings — from here.
#
# ── THE SPLIT THIS ENFORCES ────────────────────────────────────────────────────────────────────
#
# A catalogue holds what is true of the software ANYWHERE. A declaration holds what is true of ONE
# cluster. Four fields are split down the middle rather than assigned to a side, and each is
# refused in both directions:
#
#   state       catalogue: WHERE inside the container   declaration: WHAT BACKS IT
#   probes      catalogue: WHICH probes, WHAT they ask  declaration: THIS cluster's budget
#   credentials catalogue: WHICH VARIABLES carry them   declaration: WHICH SECRET delivers them
#   hardening   catalogue: what the software TOLERATES  declaration: whether to STAMP it
#
# ── WHAT IS DELIBERATELY NOT HERE ──────────────────────────────────────────────────────────────
#
# No option forwards a nested attrset into the grammar untouched. `resources` names four scalars
# rather than taking the grammar's `attrsOf str`, because a free-form resource map is how a device
# request — which is a catalogue fact and belongs to the software — gets smuggled in through a
# deployment. Hardening CLASSES are not declarable at all: they are catalogued, and a deployment
# gets one boolean saying whether they are stamped. Anything genuinely beyond this vocabulary is a
# typed merge on the rendered object in the consumer's own tree, where somebody types it on
# purpose and a reader can count it.
#
# ── THE TAIL ───────────────────────────────────────────────────────────────────────────────────
#
# Nine catalogue fields are read by most translators; roughly sixty are read by exactly one — WOPI
# hosts, a retention argument, a write probe, a GPU hook. Those are not boilerplate and pretending
# they were universal would be a worse lie than the copies. A repository passes `extend` to add
# what only it knows, and `extraOptions` for the declaration terms that go with it.
#
{ lib }:

let
  # ── Entry normalisation ──────────────────────────────────────────────────────────────────────
  #
  # The catalogues agree on WHICH facts they carry and disagree on the SHAPE of two of them, for
  # no reason beyond the order they were written in. Both spellings are accepted and normalised
  # here rather than rewritten in thirteen catalogues, because a catalogue's job is to be true and
  # `ports.http = 8080` is exactly as true as `ports.http = { number = 8080; }`.
  normalisePort = p: if lib.isInt p then { number = p; } else p;

  # ONE VOLUME, SEVERAL PLACES. Real software mounts one directory at four to six paths -- a
  # config subdirectory, a data subdirectory, a log subdirectory, each a `subPath` of the same
  # volume. A catalogue may therefore write one mount path or a list of them, and the shorthand is
  # the list of length one.
  mountsOfEntry =
    e:
    if lib.isString e then
      [ { mountPath = e; } ]
    else if (e.mounts or [ ]) != [ ] then
      e.mounts
    else
      [ { mountPath = e.mountPath; } ];

  # ORDER IS SEMANTIC and is preserved: the first mount takes the volume's own name and the rest
  # take ordinals, so the attribute sort reproduces exactly what the catalogue wrote. A factory
  # that reordered, deduped or re-keyed this list would move mount zero.
  pathsOfEntry = e: map (m: m.mountPath) (mountsOfEntry e);

  mountPathOf = e: (lib.head (mountsOfEntry e)).mountPath;
  entryReadOnly = e: if lib.isString e then null else (e.readOnly or null);

  # Probes arrive two ways: a `probes` attrset keyed by kind, or one field per kind. Same fact.
  probeShapesOf =
    entry:
    if entry ? probes then
      entry.probes
    else
      lib.filterAttrs (_: v: v != null) {
        readiness = entry.readiness or null;
        liveness = entry.liveness or null;
        startup = entry.startup or null;
      };

  dropNulls = lib.filterAttrs (_: v: v != null);
in

{
  namespace,
  optionPath ? [ namespace ],
  catalogue ? null,
  roots ? null,
  root ? "applications",
  selector ? "app",
  platformOption ? "clusterPlatform",
  publishPlatformOptions ? true,
  platformOf ? null,
  originOptionPath ? null,
  extraPlatformOptions ? { },
  extraNamespaceOptions ? { },
  extraOptions ? { },
  extend ? (
    _entry: _w: app:
    app
  ),
  extraAssertions ? (_workloads: [ ]),
  extraWarnings ? (_workloads: [ ]),
  extraConfig ? (_workloads: { }),
}:

{
  config,
  lib,
  options,
  ...
}:

let
  inherit
    (import ./consumer-roots.nix {
      inherit
        volumeNameOf
        lib
        config
        options
        namespace
        optionPath
        catalogue
        roots
        root
        selector
        platformOption
        platformOf
        originOptionPath
        extraOptions
        extend
        ;
    })
    checkedOptionPath
    optionPathText
    originOptionPathText
    cfg
    platform
    addressingIsDefined
    workloadDefaults
    rootSpecs
    usesCommonOption
    anyRootUsesCommonOption
    selectionOf
    entryOf
    allWorkloads
    isKind
    workloads
    manifestWorkloads
    referenceWorkloads
    commonStateWorkloads
    nonGrammarSlotWorkloads
    addressingAvailabilityAssertions
    ;
  inherit
    (import ./consumer-state.nix {
      inherit
        lib
        catalogue
        roots
        root
        normalisePort
        mountsOfEntry
        entryReadOnly
        probeShapesOf
        dropNulls
        ;
    })
    imageOf
    portsOf
    volumeNameOf
    sharedWithOf
    backingKeyOf
    physicalStateKeys
    renderedVolumeNameOf
    sharedStateKeys
    backingsAllowed
    backingChosen
    joinSubPath
    stateOf
    probesOf
    ;
  inherit
    (import ./consumer-containers.nix {
      inherit
        platform
        usesCommonOption
        imageOf
        renderedVolumeNameOf
        joinSubPath
        lib
        catalogue
        root
        normalisePort
        dropNulls
        ;
    })
    securityOf
    resourcesOf
    secretFor
    secretsOf
    companionsOf
    initOf
    resourcesFrom
    requiresEnvOf
    selfEnvOf
    identityOf
    ;
  inherit
    (import ./consumer-render.nix {
      inherit
        platform
        usesCommonOption
        imageOf
        portsOf
        stateOf
        probesOf
        securityOf
        resourcesOf
        secretsOf
        companionsOf
        initOf
        resourcesFrom
        requiresEnvOf
        selfEnvOf
        identityOf
        lib
        namespace
        catalogue
        extend
        ;
    })
    digits
    isAddress
    addressingOf
    renderNameOf
    mkApp
    mkManifestApplication
    ;
  inherit
    (import ./consumer-state-assertions.nix {
      inherit
        usesCommonOption
        workloads
        commonStateWorkloads
        volumeNameOf
        sharedWithOf
        backingKeyOf
        physicalStateKeys
        sharedStateKeys
        backingsAllowed
        backingChosen
        secretFor
        lib
        namespace
        catalogue
        roots
        root
        probeShapesOf
        ;
    })
    stateAssertions
    probeAssertions
    credentialAssertions
    imageAssertions
    ;
  inherit
    (import ./consumer-readiness.nix {
      inherit
        workloads
        commonStateWorkloads
        backingKeyOf
        renderedVolumeNameOf
        sharedStateKeys
        isAddress
        lib
        namespace
        catalogue
        pathsOfEntry
        mountPathOf
        ;
    })
    severityOf
    withBecause
    idleAssertions
    idleWarnings
    requiresAssertions
    nestingAssertions
    nestingWarnings
    ;
  inherit
    (import ./consumer-identity.nix {
      inherit
        usesCommonOption
        workloads
        commonStateWorkloads
        volumeNameOf
        physicalStateKeys
        digits
        isAddress
        severityOf
        withBecause
        lib
        namespace
        catalogue
        root
        ;
    })
    identityAssertions
    containerAssertions
    volumeNameAssertions
    authAssertions
    authWarnings
    replicaAssertions
    publicUrlAssertions
    ;
  inherit
    (import ./consumer-dispatch.nix {
      inherit
        originOptionPathText
        platform
        rootSpecs
        usesCommonOption
        allWorkloads
        isKind
        workloads
        manifestWorkloads
        renderNameOf
        lib
        namespace
        catalogue
        root
        ;
    })
    anchorAssertions
    slotAssertions
    dispatchAssertions
    declarationNameAssertions
    renderNameAssertions
    applicationKeyAssertions
    rootAssertions
    rootWarnings
    dispatchWarnings
    builtinWarnings
    ;
  inherit (import ./consumer-types.nix { inherit lib options catalogue; })
    probeBudgetType
    backingType
    resourceScalars
    ;
  inherit
    (import ./consumer-common-options.nix {
      inherit
        optionPathText
        platform
        workloads
        probeBudgetType
        backingType
        resourceScalars
        lib
        config
        options
        namespace
        catalogue
        platformOption
        ;
    })
    commonOptions
    ;
  inherit
    (import ./consumer-root-options.nix {
      inherit
        cfg
        platform
        workloadDefaults
        selectionOf
        entryOf
        commonOptions
        lib
        config
        options
        namespace
        catalogue
        root
        selector
        extraOptions
        ;
    })
    rootOption
    ;
  inherit
    (import ./consumer-platform-options.nix {
      inherit
        platform
        rootSpecs
        anyRootUsesCommonOption
        workloads
        rootOption
        lib
        options
        namespace
        roots
        platformOption
        publishPlatformOptions
        platformOf
        extraPlatformOptions
        extraNamespaceOptions
        ;
    })
    checkedExtraNamespaceOptions
    rootOptionDeclarations
    platformOptionDeclarations
    ;

in
import ./consumer-module.nix {
  inherit
    checkedOptionPath
    platform
    addressingIsDefined
    allWorkloads
    workloads
    manifestWorkloads
    referenceWorkloads
    nonGrammarSlotWorkloads
    addressingAvailabilityAssertions
    renderNameOf
    mkApp
    mkManifestApplication
    stateAssertions
    probeAssertions
    credentialAssertions
    imageAssertions
    idleAssertions
    idleWarnings
    requiresAssertions
    nestingAssertions
    nestingWarnings
    identityAssertions
    containerAssertions
    volumeNameAssertions
    authAssertions
    authWarnings
    replicaAssertions
    publicUrlAssertions
    anchorAssertions
    slotAssertions
    dispatchAssertions
    declarationNameAssertions
    renderNameAssertions
    applicationKeyAssertions
    rootAssertions
    rootWarnings
    dispatchWarnings
    builtinWarnings
    checkedExtraNamespaceOptions
    rootOptionDeclarations
    platformOptionDeclarations
    options
    config
    lib
    namespace
    root
    extraAssertions
    extraWarnings
    extraConfig
    ;
}
