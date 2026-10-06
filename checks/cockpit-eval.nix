# SPDX-License-Identifier: MIT OR Apache-2.0
# Proves the cockpit module resolves what it claims and REFUSES what it claims to refuse, both
# directions, through the real renderer and the real app grammar.
#
# Both halves matter and neither is enough alone. A guard nobody has watched fire is a comment; a
# guard that fires on everything is a wall. So every case below is a complete, otherwise-valid
# surface with exactly one thing wrong, and the `control` case is the same shape with nothing wrong
# and MUST render -- without it, a typo in the shared base would make every other case "pass" for
# the wrong reason.
#
# FOUR OF THE REFUSALS ARE NOT GUARDS AT ALL. Naming a face the catalogue does not hold, leaving
# out the version, leaving out the namespace, and writing a probe budget with a number missing fail
# as a type error and as missing required options -- not as assertions. That is the stronger kind:
# a boundary nobody has to remember, because it is unwritable rather than refused. `tryEval` cannot
# tell those apart from a guard, so the ones that ARE guards additionally have their message
# asserted by content.
#
# TWO ENVIRONMENTS, because one of the claims is about composition rather than about a value. The
# cockpit imports the grammar itself, so it must render with nothing else beside it; and it hands
# the band model its terms only when a surface claims a position, so claiming one without that
# module in the render has to say so rather than fail on an option that does not exist.
{
  pkgs,
  lib,
  nixidy,
  cockpitModule,
  addressingModule,
  values,
}:

let
  inherit
    (import ./cockpit-eval-fixtures.nix {
      inherit
        pkgs
        lib
        nixidy
        cockpitModule
        addressingModule
        values
        ;
    })
    with'
    base
    mkEnv
    mkEnvNoBandModel
    rendersIn
    renders
    failsWithIn
    failsWith
    warnsWith
    failureCountWith
    warningCountWith
    emptyCfg
    goodCfg
    acceptedCfg
    secondSurface
    aloneWith
    acceptedEmptyStart
    overriddenPlatformCfg
    unslotted
    unslottedCfg
    parkedWithSlotCfg
    claimBacked
    claimBackedCfg
    factoryOnlyTerms
    widenedStateTerms
    surfaceTermConfig
    stateTermConfig
    ;
  results = {
    "the example surface renders -- without this every refusal below could pass for the wrong reason" =
      import
        ./cockpit-eval/results-the-example-surface-renders----without-this-every-refusal-below-could-pass-for-the-wrong-reason.nix
        { inherit base renders; };
    "an undeclared cockpit renders no apps at all, rather than a default one" =
      import
        ./cockpit-eval/results-an-undeclared-cockpit-renders-no-apps-at-all-rather-than-a-default-one.nix
        { inherit emptyCfg; };
    "a parked declaration is a declaration that renders nothing" =
      import ./cockpit-eval/results-a-parked-declaration-is-a-declaration-that-renders-nothing.nix
        { inherit lib goodCfg; };
    "the factory preserves the exact flat cockpit platform schema" =
      import ./cockpit-eval/results-the-factory-preserves-the-exact-flat-cockpit-platform-schema.nix
        { inherit goodCfg; };
    "flat origin and project overrides remain the renderer's inputs" =
      import ./cockpit-eval/results-flat-origin-and-project-overrides-remain-the-renderer-s-inputs.nix
        { inherit overriddenPlatformCfg; };
    "the cockpit alone composes the grammar it defines into, with nothing else in the render" =
      import
        ./cockpit-eval/results-the-cockpit-alone-composes-the-grammar-it-defines-into-with-nothing-else-in-the-render.nix
        { inherit mkEnvNoBandModel rendersIn aloneWith; };
    "the catalogue supplies the port, and the declaration never states one" =
      import
        ./cockpit-eval/results-the-catalogue-supplies-the-port-and-the-declaration-never-states-one.nix
        { inherit goodCfg; };
    "a version becomes the tag, and a whole reference overrides it" =
      import ./cockpit-eval/results-a-version-becomes-the-tag-and-a-whole-reference-overrides-it.nix
        {
          inherit
            lib
            base
            mkEnv
            goodCfg
            ;
        };
    "the catalogue supplies WHERE a directory lives and the declaration supplies WHAT BACKS IT" =
      import
        ./cockpit-eval/results-the-catalogue-supplies-WHERE-a-directory-lives-and-the-declaration-supplies-WHAT-BACKS-IT.nix
        { inherit goodCfg; };
    "the catalogue owns the datastores' own paths, and they land inside the backed directory" =
      import
        ./cockpit-eval/results-the-catalogue-owns-the-datastores-own-paths-and-they-land-inside-the-backed-directory.nix
        { inherit lib goodCfg; };
    "the image starting as root is knowledge, and the identity it drops to is a value" =
      import
        ./cockpit-eval/results-the-image-starting-as-root-is-knowledge-and-the-identity-it-drops-to-is-a-value.nix
        { inherit goodCfg; };
    "the catalogue names the probes and the page that answers them, the declaration budgets them" =
      import
        ./cockpit-eval/results-the-catalogue-names-the-probes-and-the-page-that-answers-them-the-declaration-budgets-them.nix
        { inherit goodCfg; };
    "nothing is accepted that the catalogue refuses, so the count is empty" =
      import
        ./cockpit-eval/results-nothing-is-accepted-that-the-catalogue-refuses-so-the-count-is-empty.nix
        { inherit goodCfg; };
    "a Secret is named and never carried" =
      import ./cockpit-eval/results-a-Secret-is-named-and-never-carried.nix
        { inherit goodCfg; };
    "the band model gets its terms because a position was claimed, and the report holds it" =
      import
        ./cockpit-eval/results-the-band-model-gets-its-terms-because-a-position-was-claimed-and-the-report-holds-it.nix
        { inherit goodCfg; };
    "legacy and factory reports describe the same enabled declarations" =
      import ./cockpit-eval/results-legacy-and-factory-reports-describe-the-same-enabled-declarations.nix
        { inherit goodCfg; };
    "a parked slot is absent from every occupancy and rendering report" =
      import ./cockpit-eval/results-a-parked-slot-is-absent-from-every-occupancy-and-rendering-report.nix
        { inherit parkedWithSlotCfg; };
    "an enabled unslotted surface receives no addressing terms" =
      import ./cockpit-eval/results-an-enabled-unslotted-surface-receives-no-addressing-terms.nix
        { inherit unslottedCfg; };
    "a face the catalogue does not hold is not a value this option has" =
      import ./cockpit-eval/results-a-face-the-catalogue-does-not-hold-is-not-a-value-this-option-has.nix
        { inherit with' renders; };
    "a surface with no version is refused, because a floating tag is not a default anyone can pick" =
      import
        ./cockpit-eval/results-a-surface-with-no-version-is-refused-because-a-floating-tag-is-not-a-default-anyone-can-pick.nix
        { inherit nixidy mkEnvNoBandModel rendersIn; };
    "a surface with no namespace is refused, because which namespaces exist is one cluster's shape" =
      import
        ./cockpit-eval/results-a-surface-with-no-namespace-is-refused-because-which-namespaces-exist-is-one-cluster-s-shape.nix
        { inherit nixidy mkEnvNoBandModel rendersIn; };
    "factory-only workload terms remain structurally unwritable" =
      import ./cockpit-eval/results-factory-only-workload-terms-remain-structurally-unwritable.nix
        {
          inherit
            with'
            lib
            renders
            factoryOnlyTerms
            surfaceTermConfig
            ;
        };
    "the widened common state fields remain structurally unwritable" =
      import ./cockpit-eval/results-the-widened-common-state-fields-remain-structurally-unwritable.nix
        {
          inherit
            with'
            lib
            renders
            widenedStateTerms
            stateTermConfig
            ;
        };
    "backing a directory the face does not write is refused" =
      import ./cockpit-eval/results-backing-a-directory-the-face-does-not-write-is-refused.nix
        { inherit with' failsWith; };
    "leaving the directory it DOES write unbacked is refused" =
      import ./cockpit-eval/results-leaving-the-directory-it-DOES-write-unbacked-is-refused.nix
        { inherit lib base failsWith; };
    "a directory backed by both a claim and a node path is refused" =
      import ./cockpit-eval/results-a-directory-backed-by-both-a-claim-and-a-node-path-is-refused.nix
        { inherit with' failsWith; };
    "a directory backed by neither a claim nor a node path is refused centrally" =
      import
        ./cockpit-eval/results-a-directory-backed-by-neither-a-claim-nor-a-node-path-is-refused-centrally.nix
        { inherit with' lib failsWith; };
    "claim-backed state remains writable and reaches the grammar" =
      import ./cockpit-eval/results-claim-backed-state-remains-writable-and-reaches-the-grammar.nix
        { inherit renders claimBacked claimBackedCfg; };
    "a directory that must already hold data may not be backed by one that gets created" =
      import
        ./cockpit-eval/results-a-directory-that-must-already-hold-data-may-not-be-backed-by-one-that-gets-created.nix
        { inherit with' failsWith; };
    "an adoption may say WHY it cannot move that backing yet, and then it renders" =
      import
        ./cockpit-eval/results-an-adoption-may-say-WHY-it-cannot-move-that-backing-yet-and-then-it-renders.nix
        { inherit renders acceptedEmptyStart; };
    "and it warns for as long as it stands, in the catalogue's words and the declaration's" =
      import
        ./cockpit-eval/results-and-it-warns-for-as-long-as-it-stands-in-the-catalogue-s-words-and-the-declaration-s.nix
        { inherit warnsWith acceptedEmptyStart; };
    "and it is countable rather than a paragraph in a commit message" =
      import ./cockpit-eval/results-and-it-is-countable-rather-than-a-paragraph-in-a-commit-message.nix
        { inherit acceptedCfg; };
    "accepting an empty start while adopting nothing is refused" =
      import ./cockpit-eval/results-accepting-an-empty-start-while-adopting-nothing-is-refused.nix
        { inherit lib failsWith acceptedEmptyStart; };
    "accepting an empty start where nothing refuses one is refused" =
      import ./cockpit-eval/results-accepting-an-empty-start-where-nothing-refuses-one-is-refused.nix
        { inherit with' failsWith; };
    "leaving a probe the catalogue names unbudgeted is refused" =
      import ./cockpit-eval/results-leaving-a-probe-the-catalogue-names-unbudgeted-is-refused.nix
        { inherit lib base failsWith; };
    "budgeting a probe the catalogue does not name is refused" =
      import ./cockpit-eval/results-budgeting-a-probe-the-catalogue-does-not-name-is-refused.nix
        { inherit with' failsWith; };
    "budgeting a probe the catalogue REFUSES is refused, in the catalogue's own words" =
      import
        ./cockpit-eval/results-budgeting-a-probe-the-catalogue-REFUSES-is-refused-in-the-catalogue-s-own-words.nix
        { inherit with' failsWith; };
    "a probe budget missing a number is not a budget this option has" =
      import ./cockpit-eval/results-a-probe-budget-missing-a-number-is-not-a-budget-this-option-has.nix
        { inherit with' lib renders; };
    "redefining a variable that describes the container's own insides is refused" =
      import
        ./cockpit-eval/results-redefining-a-variable-that-describes-the-container-s-own-insides-is-refused.nix
        { inherit with' failsWith; };
    "spelling the identity as a variable instead of as two numbers is refused" =
      import
        ./cockpit-eval/results-spelling-the-identity-as-a-variable-instead-of-as-two-numbers-is-refused.nix
        { inherit with' failsWith; };
    "a value that must survive every restart unchanged must come from a Secret" =
      import
        ./cockpit-eval/results-a-value-that-must-survive-every-restart-unchanged-must-come-from-a-Secret.nix
        { inherit lib base failsWith; };
    "writing that value into the tree instead is refused" =
      import ./cockpit-eval/results-writing-that-value-into-the-tree-instead-is-refused.nix
        { inherit with' failsWith; };
    "an image that drops privileges and is handed no identity is refused" =
      import
        ./cockpit-eval/results-an-image-that-drops-privileges-and-is-handed-no-identity-is-refused.nix
        { inherit lib base failsWith; };
    "two surfaces anchoring one namespace is refused" =
      import ./cockpit-eval/results-two-surfaces-anchoring-one-namespace-is-refused.nix
        { inherit failsWith secondSurface; };
    "two surfaces on one position is refused" =
      import ./cockpit-eval/results-two-surfaces-on-one-position-is-refused.nix
        { inherit failsWith secondSurface; };
    "namespace and slot collisions each produce one central diagnostic" =
      import ./cockpit-eval/results-namespace-and-slot-collisions-each-produce-one-central-diagnostic.nix
        { inherit failureCountWith secondSurface; };
    "claiming a position with no band model in the render is refused, by name" =
      import
        ./cockpit-eval/results-claiming-a-position-with-no-band-model-in-the-render-is-refused-by-name.nix
        { inherit mkEnvNoBandModel failsWithIn aloneWith; };
    "scale-to-zero with no wake front warns rather than refuses" =
      import ./cockpit-eval/results-scale-to-zero-with-no-wake-front-warns-rather-than-refuses.nix
        { inherit lib base warnsWith; };
    "a face on the internet that selects no authentication provider warns" =
      import
        ./cockpit-eval/results-a-face-on-the-internet-that-selects-no-authentication-provider-warns.nix
        { inherit lib base warnsWith; };
    "the valid control has no active migration-only warning" =
      import ./cockpit-eval/results-the-valid-control-has-no-active-migration-only-warning.nix
        { inherit lib nixidy goodCfg; };
    "each cockpit warning is emitted exactly once" =
      import ./cockpit-eval/results-each-cockpit-warning-is-emitted-exactly-once.nix
        {
          inherit
            lib
            base
            warningCountWith
            acceptedEmptyStart
            ;
        };
  };

  failed = lib.filter (n: !results.${n}) (lib.attrNames results);
in
pkgs.runCommand "nixk3s-cockpit-eval" { } (
  if failed == [ ] then
    ''
      echo "nixk3s: all ${toString (lib.length (lib.attrNames results))} cockpit-eval properties hold"
      touch $out
    ''
  else
    ''
      echo "nixk3s cockpit-eval FAILED (${toString (lib.length failed)}/${toString (lib.length (lib.attrNames results))}):" >&2
      ${lib.concatMapStringsSep "\n" (n: ''echo "  - ${n}" >&2'') failed}
      exit 1
    ''
)
