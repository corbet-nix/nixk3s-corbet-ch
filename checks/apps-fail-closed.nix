# SPDX-License-Identifier: MIT OR Apache-2.0
# Proves the grammar fails CLOSED: every guard in `nixk3s.apps` is checked in
# the failing direction, because a guard nobody has seen fire is a comment.
#
# Each case below is a complete, otherwise-valid app declaration with exactly
# one thing wrong, rendered through real nixidy. `builtins.tryEval` catches the
# resulting throw; a case that RENDERS is a failed check. The `control` cases are
# the same shape with nothing wrong and must succeed — without them, a typo in
# the shared base would make every other case "pass" for the wrong reason.
#
# AND EVERY REFUSAL MUST COME WITH A MESSAGE. `tryEval` can only say THAT a
# declaration was refused, so a case that is refused by a typo, or by a guard
# other than the one it was written for, passes silently. So the assertion-shaped
# cases are also read back through `applications.<app>.assertions` — where this
# grammar states them — and one that produces no failing assertion at all fails
# this check. The ILL-TYPED cases are held
# separately and never read that way, deliberately: an ill-typed definition
# throws while the assertion list is being BUILT, so there is no message to
# read and asking for one would throw rather than return.
{
  pkgs,
  lib,
  nixidy,
  appsModule,
  tenancyModule,
}:
let
  inherit
    (import ./apps-fail-closed-fixtures.nix {
      inherit
        pkgs
        lib
        nixidy
        appsModule
        tenancyModule
        oneAppCases
        illTypedCases
        ;
    })
    base
    goodApp
    companionImage
    goodMulti
    mkEnv
    renders
    failures
    assertionCases
    mustFail
    ;
  oneAppCases = {
    stranded-outside-project-destinations =
      import ./apps-fail-closed/oneAppCases-stranded-outside-project-destinations.nix
        { inherit goodApp; };
    targets-a-project-tenancy-never-defines =
      import ./apps-fail-closed/oneAppCases-targets-a-project-tenancy-never-defines.nix
        { inherit goodApp; };
    address-literal-in-env = import ./apps-fail-closed/oneAppCases-address-literal-in-env.nix {
      inherit goodApp;
    };
    address-literal-in-image-registry =
      import ./apps-fail-closed/oneAppCases-address-literal-in-image-registry.nix
        { inherit goodApp; };
    ipv6-literal-in-env = import ./apps-fail-closed/oneAppCases-ipv6-literal-in-env.nix {
      inherit goodApp;
    };
    claim-that-is-really-a-path =
      import ./apps-fail-closed/oneAppCases-claim-that-is-really-a-path.nix
        { inherit goodApp; };
    state-with-no-backing = import ./apps-fail-closed/oneAppCases-state-with-no-backing.nix {
      inherit goodApp;
    };
    state-with-both-backings = import ./apps-fail-closed/oneAppCases-state-with-both-backings.nix {
      inherit goodApp;
    };
    hostpath-that-is-not-absolute =
      import ./apps-fail-closed/oneAppCases-hostpath-that-is-not-absolute.nix
        { inherit goodApp; };
    hostpath-type-on-claim-backed-state =
      import ./apps-fail-closed/oneAppCases-hostpath-type-on-claim-backed-state.nix
        { inherit goodApp renders; };
    replica-count-on-an-app-that-sleeps =
      import ./apps-fail-closed/oneAppCases-replica-count-on-an-app-that-sleeps.nix
        { inherit goodApp; };
    secret-that-is-really-a-path =
      import ./apps-fail-closed/oneAppCases-secret-that-is-really-a-path.nix
        { inherit goodApp; };
    secret-referenced-but-never-consumed =
      import ./apps-fail-closed/oneAppCases-secret-referenced-but-never-consumed.nix
        { inherit goodApp; };
    secret-mount-that-is-not-absolute =
      import ./apps-fail-closed/oneAppCases-secret-mount-that-is-not-absolute.nix
        { inherit goodApp; };
    env-and-secret-collide-on-one-variable =
      import ./apps-fail-closed/oneAppCases-env-and-secret-collide-on-one-variable.nix
        { inherit goodApp; };
    probe-on-an-undeclared-port =
      import ./apps-fail-closed/oneAppCases-probe-on-an-undeclared-port.nix
        { inherit goodApp; };
    liveness-probe-on-an-undeclared-port =
      import ./apps-fail-closed/oneAppCases-liveness-probe-on-an-undeclared-port.nix
        { inherit goodApp; };
    exposed-with-nothing-to-expose =
      import ./apps-fail-closed/oneAppCases-exposed-with-nothing-to-expose.nix
        { inherit goodApp; };
    wake-front-on-an-always-on-app =
      import ./apps-fail-closed/oneAppCases-wake-front-on-an-always-on-app.nix
        { inherit goodApp; };
    gpu-scale-to-zero-fronted-by-the-wrong-thing =
      import ./apps-fail-closed/oneAppCases-gpu-scale-to-zero-fronted-by-the-wrong-thing.nix
        { inherit goodApp; };
    state-with-two-of-the-five-backings =
      import ./apps-fail-closed/oneAppCases-state-with-two-of-the-five-backings.nix
        { inherit goodApp; };
    configmap-that-is-really-a-path =
      import ./apps-fail-closed/oneAppCases-configmap-that-is-really-a-path.nix
        { inherit goodApp; };
    state-secret-that-is-really-a-path =
      import ./apps-fail-closed/oneAppCases-state-secret-that-is-really-a-path.nix
        { inherit goodApp; };
    mounts-and-mountpath-on-one-volume =
      import ./apps-fail-closed/oneAppCases-mounts-and-mountpath-on-one-volume.nix
        { inherit goodApp; };
    state-no-container-mounts = import ./apps-fail-closed/oneAppCases-state-no-container-mounts.nix {
      inherit goodApp;
    };
    mount-path-that-is-not-absolute =
      import ./apps-fail-closed/oneAppCases-mount-path-that-is-not-absolute.nix
        { inherit goodApp; };
    subpath-that-is-absolute = import ./apps-fail-closed/oneAppCases-subpath-that-is-absolute.nix {
      inherit goodApp;
    };
    subpath-that-escapes-the-volume =
      import ./apps-fail-closed/oneAppCases-subpath-that-escapes-the-volume.nix
        { inherit goodApp; };
    two-volumes-on-one-path-in-one-container =
      import ./apps-fail-closed/oneAppCases-two-volumes-on-one-path-in-one-container.nix
        { inherit goodApp; };
    state-key-colliding-with-an-ordinal-mount-key =
      import ./apps-fail-closed/oneAppCases-state-key-colliding-with-an-ordinal-mount-key.nix
        { inherit goodApp; };
    items-on-a-backing-with-no-keys =
      import ./apps-fail-closed/oneAppCases-items-on-a-backing-with-no-keys.nix
        { inherit goodApp; };
    items-path-that-is-absolute =
      import ./apps-fail-closed/oneAppCases-items-path-that-is-absolute.nix
        { inherit goodApp; };
    items-path-that-escapes-the-volume =
      import ./apps-fail-closed/oneAppCases-items-path-that-escapes-the-volume.nix
        { inherit goodApp; };
    identity-the-site-never-defined =
      import ./apps-fail-closed/oneAppCases-identity-the-site-never-defined.nix
        { inherit goodApp; };
    identity-env-that-names-a-number-nothing-supplies =
      import ./apps-fail-closed/oneAppCases-identity-env-that-names-a-number-nothing-supplies.nix
        { inherit goodApp; };
    identity-env-colliding-with-a-plain-variable =
      import ./apps-fail-closed/oneAppCases-identity-env-colliding-with-a-plain-variable.nix
        { inherit goodApp; };
    kubelet-ownership-of-a-backing-with-no-files-to-own =
      import ./apps-fail-closed/oneAppCases-kubelet-ownership-of-a-backing-with-no-files-to-own.nix
        { inherit goodApp; };
    kubelet-ownership-with-no-identity-to-chown-to =
      import ./apps-fail-closed/oneAppCases-kubelet-ownership-with-no-identity-to-chown-to.nix
        { inherit goodApp; };
    app-that-grants-privilege-escalation =
      import ./apps-fail-closed/oneAppCases-app-that-grants-privilege-escalation.nix
        { inherit goodApp; };
    companion-that-grants-privilege-escalation =
      import ./apps-fail-closed/oneAppCases-companion-that-grants-privilege-escalation.nix
        { inherit goodApp companionImage; };
    init-container-that-grants-privilege-escalation =
      import ./apps-fail-closed/oneAppCases-init-container-that-grants-privilege-escalation.nix
        { inherit goodApp companionImage; };
    single-writer-with-two-replicas =
      import ./apps-fail-closed/oneAppCases-single-writer-with-two-replicas.nix
        { inherit goodApp; };
    two-containers-with-one-name =
      import ./apps-fail-closed/oneAppCases-two-containers-with-one-name.nix
        { inherit goodApp companionImage; };
    two-init-containers-with-one-name =
      import ./apps-fail-closed/oneAppCases-two-init-containers-with-one-name.nix
        { inherit goodApp companionImage; };
    port-name-claimed-by-two-containers =
      import ./apps-fail-closed/oneAppCases-port-name-claimed-by-two-containers.nix
        { inherit goodApp companionImage; };
    companion-mounting-a-volume-the-app-does-not-declare =
      import ./apps-fail-closed/oneAppCases-companion-mounting-a-volume-the-app-does-not-declare.nix
        { inherit goodApp companionImage; };
    init-container-mounting-a-volume-the-app-does-not-declare =
      import ./apps-fail-closed/oneAppCases-init-container-mounting-a-volume-the-app-does-not-declare.nix
        { inherit goodApp companionImage; };
    companion-mount-that-is-not-absolute =
      import ./apps-fail-closed/oneAppCases-companion-mount-that-is-not-absolute.nix
        { inherit goodApp companionImage; };
    companion-subpath-that-escapes-the-volume =
      import ./apps-fail-closed/oneAppCases-companion-subpath-that-escapes-the-volume.nix
        { inherit goodApp companionImage; };
    secret-addressed-to-a-container-that-does-not-exist =
      import ./apps-fail-closed/oneAppCases-secret-addressed-to-a-container-that-does-not-exist.nix
        { inherit goodApp renders; };
    secret-addressed-to-an-empty-container-list =
      import ./apps-fail-closed/oneAppCases-secret-addressed-to-an-empty-container-list.nix
        { inherit goodApp; };
    env-and-secret-collide-on-one-companion =
      import ./apps-fail-closed/oneAppCases-env-and-secret-collide-on-one-companion.nix
        { inherit goodApp companionImage; };
    companion-probing-a-port-it-does-not-declare =
      import ./apps-fail-closed/oneAppCases-companion-probing-a-port-it-does-not-declare.nix
        { inherit companionImage goodMulti; };
    app-probing-a-companions-port =
      import ./apps-fail-closed/oneAppCases-app-probing-a-companions-port.nix
        { inherit goodMulti; };
    address-literal-in-a-companions-env =
      import ./apps-fail-closed/oneAppCases-address-literal-in-a-companions-env.nix
        { inherit goodApp companionImage; };
    address-literal-in-a-companions-image-registry =
      import ./apps-fail-closed/oneAppCases-address-literal-in-a-companions-image-registry.nix
        { inherit goodApp; };
    address-literal-in-an-init-containers-args =
      import ./apps-fail-closed/oneAppCases-address-literal-in-an-init-containers-args.nix
        { inherit goodApp companionImage; };
    exposed-with-every-port-unpublished =
      import ./apps-fail-closed/oneAppCases-exposed-with-every-port-unpublished.nix
        { inherit goodApp; };
    service-port-on-a-port-that-is-never-published =
      import ./apps-fail-closed/oneAppCases-service-port-on-a-port-that-is-never-published.nix
        { inherit goodApp; };
  };

  # THE OTHER HALF OF EVERY "EXISTS FOR WHAT IT FORCES" GUARD, held apart
  # because these are refused by the type system and therefore carry no message.
  #
  # Each perturbs a value that some render site reads on ONE side of a branch
  # and nowhere else, so before the guard that reads it unconditionally existed,
  # the value was accepted, discarded, and never type-checked. Only the ill-typed
  # half proves the value is FORCED rather than merely compared — a guard that
  # compares `x == null` never forces what `x` actually is.
  illTypedCases = {
    hostpath-type-outside-its-enum-on-claim-backed-state =
      import ./apps-fail-closed/illTypedCases-hostpath-type-outside-its-enum-on-claim-backed-state.nix
        { inherit goodApp renders; };
    replica-count-that-is-not-a-count-on-an-app-that-sleeps =
      import ./apps-fail-closed/illTypedCases-replica-count-that-is-not-a-count-on-an-app-that-sleeps.nix
        { inherit goodApp; };
    items-path-that-is-not-a-path =
      import ./apps-fail-closed/illTypedCases-items-path-that-is-not-a-path.nix
        { inherit goodApp; };
    service-port-that-is-not-a-port-on-an-app-that-publishes-nothing =
      import
        ./apps-fail-closed/illTypedCases-service-port-that-is-not-a-port-on-an-app-that-publishes-nothing.nix
        { inherit goodApp; };
  };

  # Same shape, nothing wrong. If one of these fails, the harness is broken and
  # every negative case above proves nothing.
  #
  # Several of the cases perturb only a value the render DISCARDS, and a case
  # refused for the wrong reason passes this check silently: without a sleeping
  # control, "scale-to-zero was rejected at all" would read as proof that the
  # replica count was checked, and without a claim-backed one the same goes for
  # `hostPathType`. The multi-container controls are there for the same reason
  # at the other end — "a companion was rejected at all" must not be what makes
  # twenty companion cases look green.
  controls = {
    control = import ./apps-fail-closed/controls-control.nix { inherit goodApp; };
    sleeping-control = import ./apps-fail-closed/controls-sleeping-control.nix { inherit goodApp; };
    claim-backed-control = import ./apps-fail-closed/controls-claim-backed-control.nix {
      inherit goodApp;
    };
    multi-container-control = import ./apps-fail-closed/controls-multi-container-control.nix {
      inherit companionImage goodMulti;
    };
    identity-control = import ./apps-fail-closed/controls-identity-control.nix { inherit goodApp; };
    env-identity-control = import ./apps-fail-closed/controls-env-identity-control.nix {
      inherit goodApp;
    };
    root-identity-control = import ./apps-fail-closed/controls-root-identity-control.nix {
      inherit goodApp renders;
    };
    unpublished-control = import ./apps-fail-closed/controls-unpublished-control.nix {
      inherit goodApp renders;
    };
    companion-only-port-control = import ./apps-fail-closed/controls-companion-only-port-control.nix {
      inherit goodApp companionImage;
    };
  };

  wronglyRendered = lib.attrNames (lib.filterAttrs (_: v: v) (lib.mapAttrs (_: renders) mustFail));

  # A case refused without an assertion of its own was stopped by something
  # other than the guard it was written for — a typo in the case, or a
  # neighbouring guard firing first — and proves nothing about that guard.
  silentlyRefused = lib.attrNames (
    lib.filterAttrs (_: values: failures values == [ ]) assertionCases
  );

  brokenControls = lib.attrNames (
    lib.filterAttrs (_: v: !v) (
      lib.mapAttrs (_: app: renders { nixk3s.apps.example-control = app; }) controls
    )
  );

  # Two guards are about the PLATFORM rather than about one app, so they need a
  # different base than `mustFail` builds.
  withPlatform =
    values:
    let
      env = nixidy.lib.mkEnv {
        inherit pkgs;
        modules = [
          appsModule
          tenancyModule
          base
          values
        ];
      };
    in
    (builtins.tryEval (builtins.seq env.environmentPackage.drvPath true)).success;

  # A GPU app checked against a platform that has not named its device
  # resource — the "no silent default" guard.
  gpuWithoutResourceName = withPlatform {
    nixk3s.appPlatform.gpuResourceName = lib.mkForce null;
    nixk3s.apps.example-gpu = goodApp // {
      gpu = true;
    };
  };

  # `root` is the sentinel an app uses to say its image must start as uid 0.
  # A registry entry of that name would turn the statement into an ordinary
  # lookup, and the exception would stop being countable.
  identitiesShadowingRoot = withPlatform {
    nixk3s.appPlatform.identities.root = {
      uid = 0;
      gid = 0;
    };
    nixk3s.apps.example-control = goodApp;
  };
in
lib.throwIf (brokenControls != [ ])
  (
    "nixk3s.apps fail-closed check is broken: these control apps do not render, so every negative case "
    + "below proves nothing: "
    + lib.concatStringsSep ", " brokenControls
  )
  (
    lib.throwIf (wronglyRendered != [ ])
      (
        "nixk3s.apps rendered declarations it must have refused: "
        + lib.concatStringsSep ", " wronglyRendered
      )
      (
        lib.throwIf (silentlyRefused != [ ])
          (
            "nixk3s.apps refused these without an assertion message, so something other than its own guards "
            + "stopped them — a typo in the case, or a neighbouring guard firing first: "
            + lib.concatStringsSep ", " silentlyRefused
          )
          (
            lib.throwIf gpuWithoutResourceName
              "nixk3s.apps rendered a GPU app while `appPlatform.gpuResourceName` was unset; the pod would schedule with no device and no error."
              (
                lib.throwIf identitiesShadowingRoot
                  (
                    "nixk3s.apps rendered while `appPlatform.identities` defined a role called `root`. That name is "
                    + "the sentinel an app uses to say its image must start as uid 0; shadowing it turns the "
                    + "statement into an ordinary lookup and the exception stops being countable."
                  )
                  (
                    pkgs.writeText "nixk3s-apps-fail-closed" ''
                      the controls render:
                      ${lib.concatMapStringsSep "\n" (n: "  renders: ${n}") (lib.attrNames controls)}

                      and every guard fires, with a message of its own:
                      ${lib.concatMapStringsSep "\n" (n: "  refused: ${n}") (lib.attrNames assertionCases)}
                        refused: gpu-without-a-named-device-resource
                        refused: identity-registry-shadowing-the-root-sentinel

                      and every option some render site reads on only one side of a branch
                      is FORCED, so its type is checked whichever branch is taken:
                      ${lib.concatMapStringsSep "\n" (n: "  refused: ${n}") (lib.attrNames illTypedCases)}
                    ''
                  )
              )
          )
      )
  )
