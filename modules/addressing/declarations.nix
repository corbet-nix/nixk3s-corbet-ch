# SPDX-License-Identifier: MIT OR Apache-2.0
{
  cfg,
  apps,
  enabledApps,
  bandNames,
  reservationAssertions,
  reportOf,
  bandAssertions,
  appAssertions,
  capacityWarnings,
  bandGrammar,
  appGrammar,
  appWarnings,
  config,
  lib,
  options,
}:

{
  # The two terms this model adds to the app grammar. They are DECLARED here,
  # beside the thing that governs them, rather than in the grammar that merely
  # carries them: `nixk3s.apps` is an attrset of submodules, so a second
  # declaration of the option merges its submodule into the first one and the
  # app keeps a single, flat vocabulary. No default, description or example
  # appears here — those belong to the declaration that owns the option.
  options.nixk3s.apps = lib.mkOption {
    type = lib.types.attrsOf (
      lib.types.submodule (
        { name, ... }: {
          options = {
            origin = lib.mkOption {
              type = lib.types.nullOr lib.types.str;
              default = null;
              description = ''
                WHICH DECLARING MODULE SET this app comes from — in practice the
                repository whose modules declare it. Not a Kubernetes namespace and
                not a cluster: it is the identity that binds a band, and every app
                declared by the same repository names the same one.

                A repository naming ITSELF is not a fleet fact, so a public module
                set may set this on its own apps; which band that origin binds is a
                fleet fact and lives in `nixk3s.addressing.bindings`, in whatever
                repository owns the fleet.

                One line per app is one line too many when a repository declares a
                dozen. Stamp them all at once instead — definitions of an attrset of
                submodules merge, so a module set can add

                ```nix
                nixk3s.apps = lib.genAttrs [ "one" "two" "three" ] (_: {
                  origin = "example-repo";
                });
                ```

                beside its declarations and leave them otherwise untouched.
              '';
            };

            slot = lib.mkOption {
              type = lib.types.nullOr lib.types.ints.unsigned;
              default = null;
              description = ''
                THE SLOT this app holds: one number, inside the band its `origin`
                binds. Not an address — the layers underneath map it into however
                many address spaces the fleet keeps, which is exactly why it must
                not move: they all move with it.

                The VALUE is a fleet fact and belongs to the private consumer that
                passes it in, exactly like `state.<name>.hostPath`. A public
                declaration takes it as a parameter and never writes one down.

                Nothing is rendered from it here. This module governs the number;
                what an address looks like is the private layer's business, and it
                reads this option to set one (a pinned ClusterIP is a typed merge
                onto the Service this grammar already renders).

                `null` means unaddressed. That is right for a portless workload; an
                app that renders a Service and leaves this null gets a warning
                naming the next free slot in its band, and is refused outright once
                that band is full.
              '';
            };
          };
        }
      )
    );
  };

  options.nixk3s.addressing = {
    enable = lib.mkEnableOption "the band model — an origin binds a band, its apps take slots inside it, and a slot outside it fails eval";

    bands = lib.mkOption {
      type = lib.types.attrsOf (
        lib.types.submodule {
          options = {
            base = lib.mkOption {
              type = lib.types.ints.unsigned;
              description = ''
                FIRST slot in this band. Where a category starts in the number
                space is the shape of somebody's fleet, so it is supplied here by
                the consumer and guessed nowhere.
              '';
            };

            size = lib.mkOption {
              type = lib.types.ints.positive;
              default = 16;
              description = ''
                How many slots the band holds, counting `base`. Sixteen by
                default, because a sixteen-wide block is one nibble of a
                byte-sized number space and that is the usual way such a space is
                cut into categories; a model cut some other way says so here.

                It is a CEILING, not a target. Nothing can extend a band, so this
                is the number of things the category will ever address — and the
                number the "band is full" eval error counts against.
              '';
            };

            description = lib.mkOption {
              type = lib.types.str;
              default = "";
              description = ''
                What this category is FOR, in a few words. Optional and worth
                writing: a band name is usually short enough to be ambiguous a
                year later, and this string is what the eval errors and the report
                have to explain themselves with.
              '';
            };
          };
        }
      );
      default = { };
      description = ''
        The bands, keyed by name. EMPTY by default and empty in this repository
        forever: which categories exist, and which run of the number space each
        one owns, is fleet layout. The mechanism is public, the map is not.

        Bands must not overlap — one slot belonging to two categories makes
        every guard here depend on attribute order — and eval fails when two do.
      '';
      example = lib.literalExpression ''
        {
          example-alpha = { base = 32; description = "one category"; };
          example-beta = { base = 48; size = 8; description = "another, half as wide"; };
        }
      '';
    };

    bindings = lib.mkOption {
      type = lib.types.attrsOf lib.types.str;
      default = { };
      description = ''
        THE BINDING: which band each declaring origin owns, as
        `<origin> = "<band>"`. One band per origin; several origins may share a
        band.

        EVERY ORIGIN MUST APPEAR HERE. An app whose origin is missing fails eval
        while this module is enabled, because an unbound repository is one whose
        apps have to be placed by hand, one at a time, forever — and the point
        of binding is that a repository can be deployed into the cluster knowing
        where its services land.

        Where the right category is genuinely not obvious, bind the band
        `fallbackBand` names — DELIBERATELY, as a written decision. There is no
        implicit fallback here on purpose: an automatic one is how everything
        ends up in the grab-bag band without anybody ever choosing it.

        The map itself is fleet layout — which repository owns which category —
        so it is EMPTY here and filled in privately, like every other value this
        repository declares and refuses to supply.
      '';
      example = lib.literalExpression ''{ example-repo = "example-alpha"; }'';
    };

    reservations = lib.mkOption {
      type = lib.types.attrsOf (
        lib.types.submodule {
          options = {
            slot = lib.mkOption {
              type = lib.types.ints.unsigned;
              description = "The position held. Same number space, same rules, as an app's own slot.";
            };
            origin = lib.mkOption {
              type = lib.types.str;
              description = ''
                Which repository's band this position is drawn from. Required, unlike an app's, because
                a reservation has no other way to say where it belongs.
              '';
            };
            note = lib.mkOption {
              type = lib.types.str;
              description = "What holds it, in a few words, for whoever reads the occupancy report.";
            };
          };
        }
      );
      default = { };
      description = ''
        POSITIONS HELD BY SOMETHING THIS MODULE DOES NOT RENDER.

        Occupancy is counted from `nixk3s.apps`, which is the right default: an app declares a slot
        and the report shows it taken. But a fleet's number space is not owned exclusively by apps
        this grammar renders. A workload delivered as verbatim manifests, an operator that publishes
        no Service, a controller adopted from somewhere else — each can hold a real position while
        being invisible here, and the report then advertises a live address as free. That is a
        collision waiting to be allocated, and it is the failure this option exists to prevent.

        A reservation is NOT a lightweight app and must never become one. It renders nothing, it
        cannot carry ports, and it is not a place to declare workloads. It says one thing: this
        number is taken, by this origin, for this reason. Every guard that counts occupancy — the
        duplicate-slot refusal, the band's free list, `nextFree` — then sees it, because they all
        read the same claim list.

        Reachable only by the private layer, like every other value here: which numbers are taken is
        a fact about somebody's fleet.
      '';
      example = lib.literalExpression ''
        {
          pg17 = { slot = 101; origin = "example-repo"; note = "CNPG Cluster, delivered as manifests"; };
        }
      '';
    };

    gpuBand = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      description = ''
        The band an app takes when it BURNS the GPU, whatever band its origin
        bound. `null` (the default) leaves the binding as the sole answer and
        no app is ever moved.

        This is the one sanctioned way a repository addresses into two bands,
        and it is deliberately a RULE rather than a per-app escape: it keys off
        the app's own `gpu` term — a device request, which the app already
        declares because the container needs one — so nothing is decided twice
        and nothing can be applied selectively. An app that reaches a model
        through somebody else's endpoint requests no device and is therefore
        never pulled here; the test is the card, not the subject.

        The reason it exists at all is that a single physical card is contended
        for by the whole fleet, so which apps claim it should be legible from
        the address rather than by reading each repository. What an app is
        ABOUT stays its origin's business; what it CONTENDS FOR becomes the
        band's.

        Which band that is, like every other band, is fleet layout — so it is
        named here and nowhere in a public module.
      '';
    };

    fallbackBand = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      description = ''
        The band an origin binds when no category obviously fits — the
        grab-bag, named once so that "in doubt, take this one" is an answer
        somebody can look up instead of a habit.

        It is NEVER applied automatically. Nothing defaults to it, nothing falls
        back to it; an unbound origin fails eval and this option only makes the
        error able to say what to do about it. That is the entire difference
        between a documented fallback and a silent default: the first leaves a
        decision in the tree, the second leaves a mess in one band.

        `null` by default, because which band is the grab-bag is — like every
        other band — fleet layout.
      '';
    };

    warnFreeAtOrBelow = lib.mkOption {
      type = lib.types.ints.unsigned;
      default = 2;
      description = ''
        Warn about a band once it has this many free slots left, or fewer. A
        band cannot be extended, so the app after the last one is an eval error
        rather than a squeeze; this is the notice that arrives while there is
        still room to plan for it. `0` turns the warning off.
      '';
    };

    report = lib.mkOption {
      type = lib.types.attrsOf (
        lib.types.submodule {
          options = {
            base = lib.mkOption {
              type = lib.types.ints.unsigned;
              description = "First slot in the band.";
            };
            last = lib.mkOption {
              type = lib.types.ints.unsigned;
              description = "Last slot in the band.";
            };
            size = lib.mkOption {
              type = lib.types.ints.positive;
              description = "How many slots the band holds.";
            };
            taken = lib.mkOption {
              type = lib.types.attrsOf lib.types.str;
              description = ''
                Occupied slots in this band, as `"<slot>" = "<app>"`, counted by
                POSITION rather than by binding — an app whose slot landed in the
                wrong band still occupies the band it landed in.
              '';
            };
            free = lib.mkOption {
              type = lib.types.listOf lib.types.ints.unsigned;
              description = "Every free slot in the band, ascending.";
            };
            nextFree = lib.mkOption {
              type = lib.types.nullOr lib.types.ints.unsigned;
              description = ''
                The LOWEST free slot in the band, which is the one the bottom-up
                fill convention asks for — or `null` when the band is full.

                Advice, never an assignment: a band is also ordered internally
                (an operator conventionally sits just below the instances it
                operates), and only the person adding the app knows which of those
                they are adding.
              '';
            };
            origins = lib.mkOption {
              type = lib.types.listOf lib.types.str;
              description = "Declaring origins bound to this band.";
            };
          };
        }
      );
      readOnly = true;
      default = lib.genAttrs bandNames reportOf;
      defaultText = lib.literalExpression "computed from `bands` and the slots the apps claim";
      description = ''
        WHAT IS WHERE, per band: which slots are taken and by what, which are
        free, and which one to hand the next app. Read-only, computed, and the
        answer to the only question this module refuses to answer by acting —
        where does a new app go.

        Ask it directly rather than reading a table somebody maintains by hand:

        ```
        nix eval .#nixidyEnvs.<env>.config.nixk3s.addressing.report.<band>.nextFree
        ```

        The eval errors and warnings this module raises quote it too, so the
        usual way to find out is simply to add the app and read what it says.
      '';
    };
  };

  config = lib.mkMerge [
    # UNCONDITIONAL. The declaration is checked even where the model is not
    # enforced — see the grammar block above for why that is not the same
    # question as whether the band model is switched on.
    {
      nixidy.assertions = bandGrammar ++ lib.concatLists (lib.mapAttrsToList appGrammar enabledApps);
    }

    (lib.mkIf cfg.enable {
      nixidy.assertions =
        bandAssertions
        ++ reservationAssertions
        ++ lib.concatLists (lib.mapAttrsToList appAssertions enabledApps);

      nixidy.warnings = capacityWarnings ++ lib.concatLists (lib.mapAttrsToList appWarnings enabledApps);
    })
  ];
}
