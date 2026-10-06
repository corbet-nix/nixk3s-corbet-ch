# SPDX-License-Identifier: MIT OR Apache-2.0
# The consumer factory's second shape: several user-facing roots over several catalogues, with the
# rendering kind read from each selected entry. This is the shape needed by database and CI
# catalogues, where one root may contain both typed workloads and opaque/custom resources.
#
# Like consumer-eval, every refusal is checked by message. A type error can prove an option is
# structurally absent; it cannot prove a semantic guard said the right thing.
{
  pkgs,
  lib,
  nixidy,
  appsModule,
  addressingModule,
  consumerModule,
  mkConsumerModule,
  values,
}:

let
  inherit
    (import ./consumer-multi-root-fixtures.nix {
      inherit
        pkgs
        lib
        nixidy
        appsModule
        addressingModule
        consumerModule
        mkConsumerModule
        values
        ;
    })
    with'
    base
    renders
    failsWithUsing
    failsWith
    failsWithoutAddressingWith
    warnsWith
    mkSelectorConsumer
    selectorValues
    selectorFactoryEvaluates
    rejectsOptionPath
    nestedCfg
    flatPlatformCfg
    missingVersionIsTotal
    catalogueVolumeNameOf
    volumeValues
    mkVolumeEnv
    volumeRenders
    volumeCfg
    volumeWith
    sharedState
    configOf
    cfg
    names
    vendorManifests
    addressed
    addressedCfg
    missingAddressing
    withoutWorkerVersion
    oneManifest
    ;
  results = {
    "the mixed, multi-root surface renders" =
      import ./consumer-multi-root/results-the-mixed-multi-root-surface-renders.nix
        { inherit base renders; };
    "selector names are disjoint from common and extra option paths" =
      import
        ./consumer-multi-root/results-selector-names-are-disjoint-from-common-and-extra-option-paths.nix
        {
          inherit
            lib
            mkSelectorConsumer
            selectorValues
            selectorFactoryEvaluates
            ;
        };
    "optionPath preserves an existing nested public option tree without an adapter" =
      import
        ./consumer-multi-root/results-optionPath-preserves-an-existing-nested-public-option-tree-without-an-adapter.nix
        { inherit nestedCfg; };
    "optionPath rejects shapes that cannot name a module option tree" =
      import
        ./consumer-multi-root/results-optionPath-rejects-shapes-that-cannot-name-a-module-option-tree.nix
        { inherit rejectsOptionPath; };
    "a typed domain platform can leave no nested platform option subtree" =
      import
        ./consumer-multi-root/results-a-typed-domain-platform-can-leave-no-nested-platform-option-subtree.nix
        { inherit lib nixidy flatPlatformCfg; };
    "suppressing platform publication requires a resolver" =
      import ./consumer-multi-root/results-suppressing-platform-publication-requires-a-resolver.nix
        { inherit mkSelectorConsumer selectorValues selectorFactoryEvaluates; };
    "ordinary extra platform options still cannot replace built-in names" =
      import
        ./consumer-multi-root/results-ordinary-extra-platform-options-still-cannot-replace-built-in-names.nix
        {
          inherit
            lib
            mkSelectorConsumer
            selectorValues
            selectorFactoryEvaluates
            ;
        };
    "missing image inputs remain total when another assertion forces the generated app" =
      import
        ./consumer-multi-root/results-missing-image-inputs-remain-total-when-another-assertion-forces-the-generated-app.nix
        { inherit missingVersionIsTotal; };
    "a root resolves legacy camelCase state keys to explicit Kubernetes volume names everywhere" =
      import
        ./consumer-multi-root/results-a-root-resolves-legacy-camelCase-state-keys-to-explicit-Kubernetes-volume-names-everywhere.nix
        {
          inherit
            lib
            catalogueVolumeNameOf
            volumeRenders
            volumeCfg
            ;
        };
    "an invalid root-resolved volume name is still refused by the shared DNS guard" =
      import
        ./consumer-multi-root/results-an-invalid-root-resolved-volume-name-is-still-refused-by-the-shared-DNS-guard.nix
        { inherit failsWithUsing volumeValues mkVolumeEnv; };
    "two root-resolved state keys colliding on one volume name are refused centrally" =
      import
        ./consumer-multi-root/results-two-root-resolved-state-keys-colliding-on-one-volume-name-are-refused-centrally.nix
        { inherit failsWithUsing volumeValues mkVolumeEnv; };
    "semantic state directories can share one physical backing in declared mount order" =
      import
        ./consumer-multi-root/results-semantic-state-directories-can-share-one-physical-backing-in-declared-mount-order.nix
        { inherit lib volumeCfg; };
    "shared state refuses an unknown or chained owner" =
      import ./consumer-multi-root/results-shared-state-refuses-an-unknown-or-chained-owner.nix
        {
          inherit
            failsWithUsing
            catalogueVolumeNameOf
            mkVolumeEnv
            volumeWith
            sharedState
            ;
        };
    "shared state refuses a second physical backing" =
      import ./consumer-multi-root/results-shared-state-refuses-a-second-physical-backing.nix
        {
          inherit
            failsWithUsing
            catalogueVolumeNameOf
            mkVolumeEnv
            volumeWith
            sharedState
            ;
        };
    "shared state refuses implicit roots and nondeterministic mount order" =
      import
        ./consumer-multi-root/results-shared-state-refuses-implicit-roots-and-nondeterministic-mount-order.nix
        {
          inherit
            failsWithUsing
            catalogueVolumeNameOf
            mkVolumeEnv
            volumeWith
            sharedState
            ;
        };
    "shared state refuses duplicate and escaping subpaths" =
      import ./consumer-multi-root/results-shared-state-refuses-duplicate-and-escaping-subpaths.nix
        {
          inherit
            failsWithUsing
            catalogueVolumeNameOf
            mkVolumeEnv
            volumeWith
            sharedState
            ;
        };
    "entries from two roots reach the app grammar" =
      import ./consumer-multi-root/results-entries-from-two-roots-reach-the-app-grammar.nix
        { inherit lib cfg names; };
    "extraConfig can publish a sibling nixk3s subtree without replacing grammar apps" =
      import
        ./consumer-multi-root/results-extraConfig-can-publish-a-sibling-nixk3s-subtree-without-replacing-grammar-apps.nix
        { inherit lib cfg names; };
    "a chart and a fixed synthetic job take the one manifest route" =
      import
        ./consumer-multi-root/results-a-chart-and-a-fixed-synthetic-job-take-the-one-manifest-route.nix
        { inherit cfg vendorManifests; };
    "reserved rendering reports sort globally rather than by root traversal" =
      import
        ./consumer-multi-root/results-reserved-rendering-reports-sort-globally-rather-than-by-root-traversal.nix
        { inherit cfg; };
    "manifestsOf, not a hard-coded declaration field, supplies exact direct YAML" =
      import
        ./consumer-multi-root/results-manifestsOf-not-a-hard-coded-declaration-field-supplies-exact-direct-YAML.nix
        { inherit cfg vendorManifests; };
    "extensions cannot override resolver identity, tenancy, or direct-delivery safety" =
      import
        ./consumer-multi-root/results-extensions-cannot-override-resolver-identity-tenancy-or-direct-delivery-safety.nix
        { inherit cfg vendorManifests; };
    "a mixed root can replace common credentials with roles and render them through extend" =
      import
        ./consumer-multi-root/results-a-mixed-root-can-replace-common-credentials-with-roles-and-render-them-through-extend.nix
        { inherit cfg vendorManifests; };
    "a root can replace state and sizing without the common renderer inspecting their shape" =
      import
        ./consumer-multi-root/results-a-root-can-replace-state-and-sizing-without-the-common-renderer-inspecting-their-shape.nix
        { inherit lib cfg; };
    "a state replacement carries its own domain safety assertion" =
      import ./consumer-multi-root/results-a-state-replacement-carries-its-own-domain-safety-assertion.nix
        { inherit with' failsWith; };
    "extraOptions can refine an enabled common option while retaining shared rendering" =
      import
        ./consumer-multi-root/results-extraOptions-can-refine-an-enabled-common-option-while-retaining-shared-rendering.nix
        { inherit renders cfg withoutWorkerVersion; };
    "the replacement credential shape carries its own required-role guard" =
      import
        ./consumer-multi-root/results-the-replacement-credential-shape-carries-its-own-required-role-guard.nix
        { inherit with' lib failsWith; };
    "required state remains required when other catalogue state is optional" =
      import
        ./consumer-multi-root/results-required-state-remains-required-when-other-catalogue-state-is-optional.nix
        { inherit with' lib failsWith; };
    "an enabled common state term may narrow its public backing schema" =
      import
        ./consumer-multi-root/results-an-enabled-common-state-term-may-narrow-its-public-backing-schema.nix
        { inherit with' renders cfg; };
    "ordinary optional state may be absent or deliberately backed" =
      import
        ./consumer-multi-root/results-ordinary-optional-state-may-be-absent-or-deliberately-backed.nix
        { inherit with' renders cfg; };
    "conditional state is refused while forbidden and accepted when its mode enables it" =
      import
        ./consumer-multi-root/results-conditional-state-is-refused-while-forbidden-and-accepted-when-its-mode-enables-it.nix
        { inherit with' renders failsWith; };
    "a reference is reported and renders no Application" =
      import ./consumer-multi-root/results-a-reference-is-reported-and-renders-no-Application.nix
        { inherit cfg; };
    "an entry supplies a deployment default without putting the value in the catalogue renderer" =
      import
        ./consumer-multi-root/results-an-entry-supplies-a-deployment-default-without-putting-the-value-in-the-catalogue-renderer.nix
        { inherit with' configOf cfg; };
    "nameOf is the one resolved identity for grammar apps as well as direct manifests" =
      import
        ./consumer-multi-root/results-nameOf-is-the-one-resolved-identity-for-grammar-apps-as-well-as-direct-manifests.nix
        { inherit cfg; };
    "namespaces are derived from catalogue planes, with no per-workload namespace option" =
      import
        ./consumer-multi-root/results-namespaces-are-derived-from-catalogue-planes-with-no-per-workload-namespace-option.nix
        { inherit cfg; };
    "all-derived roots need no meaningless singular platform namespace" =
      import
        ./consumer-multi-root/results-all-derived-roots-need-no-meaningless-singular-platform-namespace.nix
        { inherit cfg; };
    "an entry disabled by default is absent until the declaration explicitly enables it" =
      import
        ./consumer-multi-root/results-an-entry-disabled-by-default-is-absent-until-the-declaration-explicitly-enables-it.nix
        { inherit with' configOf cfg; };
    "whole manifests beside an app are refused as a second renderer" =
      import
        ./consumer-multi-root/results-whole-manifests-beside-an-app-are-refused-as-a-second-renderer.nix
        { inherit with' failsWith oneManifest; };
    "a reference carrying manifests is refused" =
      import ./consumer-multi-root/results-a-reference-carrying-manifests-is-refused.nix
        { inherit with' failsWith oneManifest; };
    "a direct manifest cannot anchor a namespace without prune protection" =
      import
        ./consumer-multi-root/results-a-direct-manifest-cannot-anchor-a-namespace-without-prune-protection.nix
        { inherit with' failsWith; };
    "a reference cannot claim to anchor a namespace while rendering nothing" =
      import
        ./consumer-multi-root/results-a-reference-cannot-claim-to-anchor-a-namespace-while-rendering-nothing.nix
        { inherit with' renders failsWith; };
    "a misspelt entry kind is refused instead of disappearing from every partition" =
      import
        ./consumer-multi-root/results-a-misspelt-entry-kind-is-refused-instead-of-disappearing-from-every-partition.nix
        { inherit with' failsWith; };
    "a non-string entry kind reaches the same fail-closed assertion" =
      import
        ./consumer-multi-root/results-a-non-string-entry-kind-reaches-the-same-fail-closed-assertion.nix
        { inherit with' failsWith; };
    "one workload name in two roots is refused before one Application overwrites the other" =
      import
        ./consumer-multi-root/results-one-workload-name-in-two-roots-is-refused-before-one-Application-overwrites-the-other.nix
        { inherit with' failsWith; };
    "a direct Application cannot merge into a grammar Application's declaration key" =
      import
        ./consumer-multi-root/results-a-direct-Application-cannot-merge-into-a-grammar-Application-s-declaration-key.nix
        { inherit with' failsWith oneManifest; };
    "two declarations resolving through nameOf to one identity are refused centrally" =
      import
        ./consumer-multi-root/results-two-declarations-resolving-through-nameOf-to-one-identity-are-refused-centrally.nix
        { inherit with' failsWith; };
    "one slot claimed from two different roots is refused centrally" =
      import
        ./consumer-multi-root/results-one-slot-claimed-from-two-different-roots-is-refused-centrally.nix
        { inherit with' failsWith; };
    "execution roots structurally have no exposure option" =
      import ./consumer-multi-root/results-execution-roots-structurally-have-no-exposure-option.nix
        { inherit with' renders; };
    "built-in warnings ignore common terms a root structurally omits" =
      import
        ./consumer-multi-root/results-built-in-warnings-ignore-common-terms-a-root-structurally-omits.nix
        { inherit with' base warnsWith; };
    "built-in warnings remain active where the root exposes those terms" =
      import
        ./consumer-multi-root/results-built-in-warnings-remain-active-where-the-root-exposes-those-terms.nix
        { inherit with' base warnsWith; };
    "fixed-entry roots structurally have no invented selector" =
      import ./consumer-multi-root/results-fixed-entry-roots-structurally-have-no-invented-selector.nix
        { inherit with' renders; };
    "an empty manifest delivery warns and renders no direct Application" =
      import
        ./consumer-multi-root/results-an-empty-manifest-delivery-warns-and-renders-no-direct-Application.nix
        { inherit with' warnsWith; };
    "slots are collected across every root that actually exposes the term" =
      import
        ./consumer-multi-root/results-slots-are-collected-across-every-root-that-actually-exposes-the-term.nix
        { inherit cfg; };
    "manifest and reference slots become addressing reservations when an origin is active" =
      import
        ./consumer-multi-root/results-manifest-and-reference-slots-become-addressing-reservations-when-an-origin-is-active.nix
        {
          inherit
            lib
            renders
            names
            addressed
            addressedCfg
            ;
        };
    "below-grammar slots fail closed when origin is set without the addressing module" =
      import
        ./consumer-multi-root/results-below-grammar-slots-fail-closed-when-origin-is-set-without-the-addressing-module.nix
        { inherit failsWithoutAddressingWith missingAddressing; };
  };

  failed = lib.filter (n: !results.${n}) (lib.attrNames results);
in

pkgs.runCommand "nixk3s-consumer-multi-root" { } ''
  ${lib.optionalString (failed != [ ]) ''
    echo "nixk3s consumer-multi-root FAILED (${toString (lib.length failed)}/${toString (lib.length (lib.attrNames results))}):"
    ${lib.concatMapStringsSep "\n" (n: ''echo "  - ${n}"'') failed}
    exit 1
  ''}
  echo "nixk3s: all ${toString (lib.length (lib.attrNames results))} multi-root properties hold"
  touch $out
''
