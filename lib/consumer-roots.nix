# SPDX-License-Identifier: MIT OR Apache-2.0
# Plain constructor arguments preserve the consumer module fixed point.
{
  volumeNameOf,
  lib,
  config,
  options,
  namespace,
  optionPath,
  catalogue,
  roots,
  root,
  selector,
  platformOption,
  platformOf,
  originOptionPath,
  extraOptions,
  extend,
}:
let
  checkedPath =
    name: path:
    if
      !builtins.isList path || path == [ ] || !(lib.all (part: lib.isString part && part != "") path)
    then
      throw "mkConsumerModule: ${name} must be a non-empty list of non-empty strings"
    else
      path;
  checkedOptionPath = checkedPath "optionPath" optionPath;
  checkedOriginOptionPath = checkedPath "originOptionPath" (
    if originOptionPath == null then
      checkedOptionPath
      ++ [
        platformOption
        "origin"
      ]
    else
      originOptionPath
  );
  showPathPart =
    part: if builtins.match "[A-Za-z_][A-Za-z0-9_-]*" part != null then part else builtins.toJSON part;
  optionPathText = lib.concatMapStringsSep "." showPathPart checkedOptionPath;
  originOptionPathText = lib.concatMapStringsSep "." showPathPart checkedOriginOptionPath;
  cfg = lib.getAttrFromPath checkedOptionPath config;
  rawPlatform =
    if platformOf == null then
      cfg.${platformOption}
    else
      platformOf {
        consumer = cfg;
        moduleConfig = config;
      };
  platform =
    if !lib.isAttrs rawPlatform then
      throw "mkConsumerModule: platformOf must return an attribute set"
    else if !(rawPlatform ? project) || !lib.isString rawPlatform.project then
      throw "mkConsumerModule: platformOf must return a string `project`"
    else if
      !(rawPlatform ? origin) || !(rawPlatform.origin == null || lib.isString rawPlatform.origin)
    then
      throw "mkConsumerModule: platformOf must return a null or string `origin`"
    else if
      anyRootUsesCommonOption "namespace"
      && (!(rawPlatform ? namespace) || !lib.isString rawPlatform.namespace)
    then
      throw "mkConsumerModule: platformOf must return a string `namespace` when a root exposes it"
    else
      rawPlatform;
  addressingIsDefined = lib.hasAttrByPath [ "nixk3s" "addressing" "reservations" ] options;

  # Roots may remove a term structurally. The renderer still works against one total internal
  # record so an absent optional term means its closed/null value rather than an attribute error
  # that arrives before a root's own guard. These are renderer fallbacks, NOT option defaults: a
  # removed option remains unwritable, and an enabled option keeps the documented default below.
  workloadDefaults = {
    enable = true;
    version = null;
    image = null;
    manifests = [ ];
    companionImages = { };
    companionResources = { };
    initImages = { };
    objectName = null;
    replicas = null;
    namespace = null;
    createNamespace = false;
    project = null;
    slot = null;
    exposure = "internal";
    scaling = "always";
    wake = null;
    adopt = false;
    harden = true;
    state = { };
    probes = { };
    resources = {
      cpuRequest = null;
      memoryRequest = null;
      cpuLimit = null;
      memoryLimit = null;
    };
    credentials = {
      secret = null;
      keys = { };
      secrets = { };
    };
    requires = { };
    publicUrl = null;
    identity = null;
    env = { };
    args = [ ];
  };

  # ONE ROOT was enough for the first three adopters and is still the small API. `roots` is the
  # general form for catalogues whose user-facing concepts genuinely are several tables (database
  # operators/instances/tools, CI forges/servers/runners/jobs). They are normalised to the same
  # internal shape, so the old call is not a second implementation and cannot age separately.
  #
  # A root may either select from a catalogue:
  #
  #   services = { catalogue = catalogues.services; selector = "service"; ...; };
  #
  # or carry one fixed synthetic entry (a schedule is not software and has no catalogue key):
  #
  #   jobs = { entry = jobEntry; ...; };
  #
  # `kind` dispatches each SELECTED ENTRY to `app`, `manifest`, or `reference`. It is deliberately
  # a function of the entry rather than an option in the declaration: whether Postgres is an
  # operator-owned custom resource, or whether a forge is somebody else's, is knowledge about the
  # thing and cannot vary by cluster.
  rawRoots =
    if roots != null && catalogue != null then
      throw "mkConsumerModule: pass either `catalogue` (one root) or `roots` (several), never both"
    else if roots != null then
      roots
    else if catalogue != null then
      {
        ${root} = {
          inherit catalogue selector extraOptions;
          extend =
            {
              entry,
              w,
              app,
              ...
            }:
            extend entry w app;
        };
      }
    else
      throw "mkConsumerModule: one of `catalogue` or `roots` is required";

  normaliseRoot =
    rootName: r:
    let
      hasCatalogue = r ? catalogue;
      hasEntry = r ? entry;
    in
    if hasCatalogue == hasEntry then
      throw "mkConsumerModule: root `${rootName}` must define exactly one of `catalogue` or `entry`"
    else
      {
        inherit rootName;
        catalogue = r.catalogue or null;
        entry = r.entry or null;
        selector = r.selector or "app";
        selectorDefault = r.selectorDefault or null;
        selectorDescription = r.selectorDescription or null;
        enabledOptions = r.enabledOptions or null;
        disabledOptions = r.disabledOptions or [ ];
        extraOptions = r.extraOptions or { };
        enableByDefault = r.enableByDefault or (_: true);
        defaults = r.defaults or (_: { });
        kind = r.kind or (_: "app");
        namespaceOf = r.namespaceOf or ({ w, ... }: w.namespace);
        projectOf = r.projectOf or ({ w, ... }: w.project);
        createNamespaceOf = r.createNamespaceOf or ({ w, ... }: w.createNamespace or false);
        manifestsOf = r.manifestsOf or ({ w, ... }: w.manifests or [ ]);
        nameOf =
          r.nameOf or (
            { name, w, ... }:
            if (w.objectName or null) != null then w.objectName else name
          );
        volumeNameOf =
          r.volumeNameOf or (
            { w, ... }:
            key:
            let
              resolved = w.state.${key}.volumeName or null;
            in
            if resolved != null then resolved else key
          );
        requiredStateKeys = r.requiredStateKeys or ({ entry, ... }: lib.attrNames (entry.state or { }));
        allowedStateKeys = r.allowedStateKeys or ({ entry, ... }: lib.attrNames (entry.state or { }));
        extend = r.extend or ({ app, ... }: app);
        extendManifest = r.extendManifest or ({ application, ... }: application);
        assertions = r.assertions or (_: [ ]);
        warnings = r.warnings or (_: [ ]);
        description = r.description or null;
        example = r.example or null;
      };

  rootSpecs = lib.mapAttrs normaliseRoot rawRoots;

  # `extraOptions` is an overlay with two meanings. Over an ENABLED common term it refines the
  # module contract while the generic renderer stays responsible (a required string `version`,
  # for example). Over a DISABLED common term it redeclares an incompatible domain shape and the
  # root takes responsibility for rendering and guards (role credentials, legacy state/sizing).
  # Keep the marker from common-option selection rather than looking at the final option set,
  # where either kind of overlay is intentionally present.
  usesCommonOption =
    spec: option:
    if spec.enabledOptions != null then
      lib.elem option spec.enabledOptions
    else
      !(lib.elem option spec.disabledOptions);

  anyRootUsesCommonOption =
    option: lib.any (spec: usesCommonOption spec option) (lib.attrValues rootSpecs);

  selectionOf = spec: w: if spec.entry != null then spec.rootName else w.${spec.selector};

  entryOf = spec: w: if spec.entry != null then spec.entry else spec.catalogue.${w.${spec.selector}};

  contextOf =
    spec: name: declaration:
    let
      entry = entryOf spec declaration;
      selected = selectionOf spec declaration;
      w = workloadDefaults // declaration;
      base = {
        inherit
          name
          w
          entry
          selected
          platform
          ;
        inherit declaration;
        consumer = cfg;
        moduleConfig = config;
        root = spec.rootName;
        inherit spec;
      };
      kind = spec.kind base;
    in
    base // { inherit kind; };

  declaredByRoot = lib.mapAttrs (
    rootName: spec: lib.filterAttrs (_: w: w.enable) cfg.${rootName}
  ) rootSpecs;

  allWorkloads = lib.concatLists (
    lib.mapAttrsToList (
      rootName: spec: lib.mapAttrsToList (contextOf spec) declaredByRoot.${rootName}
    ) rootSpecs
  );

  # A callback is outside the module option type system. Guard its type before equality: Nix
  # cannot compare a function with a string, and a raw equality error would arrive before the
  # dispatch assertion that is meant to explain an invalid callback result.
  isKind = expected: x: lib.isString x.kind && x.kind == expected;

  workloads = lib.filter (isKind "app") allWorkloads;
  manifestWorkloads = lib.filter (isKind "manifest") allWorkloads;
  referenceWorkloads = lib.filter (isKind "reference") allWorkloads;
  commonStateWorkloads = lib.filter (x: usesCommonOption x.spec "state") workloads;
  nonGrammarSlotWorkloads = lib.filter (x: (x.w.slot or null) != null) (
    manifestWorkloads ++ referenceWorkloads
  );

  addressingAvailabilityAssertions =
    lib.optional (!addressingIsDefined && platform.origin != null && nonGrammarSlotWorkloads != [ ])
      {
        assertion = false;
        message =
          "${namespace}: manifest/reference workloads claim slots while `${originOptionPathText}` "
          + "is set, but the nixk3s addressing module is not composed. Their occupancy cannot be "
          + "published as reservations, so live slots would appear free.";
      };

  # A whole reference wins over a repository plus a tag, which is what pinning by digest looks
  # like. The catalogue never carries either: a version is a deployment's choice and a digest is
  # one deployment's proof of what it is running.
  # A CATALOGUE ENTRY MAY HAVE NO IMAGE AT ALL -- software nobody publishes a container for, where
  # upstream ships a build recipe and you bring your own. That is a fact about the software, so it
  # is the catalogue's to state, and a declaration must then carry a whole reference. Guarded
  # below rather than here: reaching for `"${null}:${version}"` replaces a sentence somebody can
  # act on with a coercion error.
in
{
  inherit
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
}
