# SPDX-License-Identifier: MIT OR Apache-2.0
{
  pkgs,
  lib,
  nixidy,
  appsModule,
  tenancyModule,
  oneAppCases,
  illTypedCases,
}:
let
  base = {
    nixidy.target.repository = "https://example.com/example-org/example-gitops.git";
    nixidy.target.branch = "main";
    nixk3s.tenancy = {
      enable = true;
      projects.apps.destinationNamespaces = [ "example-apps" ];
    };
    nixk3s.appPlatform.gpuResourceName = "example.com/gpu";
    # One role, so the identity cases have something real to resolve against
    # and something real to miss. The registry may never define `root`, which
    # is its own case below.
    nixk3s.appPlatform.identities.example-role = {
      uid = 4242;
      gid = 4242;
    };
  };

  # A declaration that is fine on its own; each case perturbs one field.
  goodApp = {
    namespace = "example-apps";
    image = "registry.example.com/example-org/example-app:1.0.0@sha256:2222222222222222222222222222222222222222222222222222222222222222";
    ports.http.number = 8080;
  };

  companionImage = "registry.example.com/example-org/example-front:1.0.0@sha256:4444444444444444444444444444444444444444444444444444444444444444";

  # The same, with a second container in the pod — the base for every case that
  # perturbs something about a companion rather than about the app.
  goodMulti = goodApp // {
    companions.web = {
      image = companionImage;
      ports.front.number = 8081;
    };
  };

  mkEnv =
    values:
    nixidy.lib.mkEnv {
      inherit pkgs;
      modules = [
        appsModule
        tenancyModule
        base
        values
      ];
    };

  renders =
    values: (builtins.tryEval (builtins.seq (mkEnv values).environmentPackage.drvPath true)).success;

  # The assertions themselves, rather than the throw they eventually cause.
  # This grammar states them PER APPLICATION — `applications.<app>.assertions` —
  # so they are read from there and not from the environment-wide list, which
  # only carries what a module wrote to `nixidy.assertions` directly.
  failures =
    values:
    lib.concatLists (
      lib.mapAttrsToList (
        _: app: map (a: a.message) (lib.filter (a: !a.assertion) app.assertions)
      ) (mkEnv values).config.applications
    );

  # Cases refused by a GUARD, which therefore owe a message.
  assertionCases = lib.mapAttrs (name: app: { nixk3s.apps.${name} = app; }) oneAppCases // {
    # The only case that needs two apps: one Namespace with two Argo owners.
    namespace-created-by-two-apps.nixk3s.apps = {
      example-first = goodApp // {
        createNamespace = true;
      };
      example-second = goodApp // {
        createNamespace = true;
      };
    };
  };

  # Cases refused by the TYPE SYSTEM, which cannot. Each perturbs a value some
  # render site reads only on one side of a branch, so before the guard that
  # reads it existed, the value was accepted, discarded, and never checked.
  typeCases = lib.mapAttrs (name: app: { nixk3s.apps.${name} = app; }) illTypedCases;

  # Every declaration that MUST fail to render, whichever way it is stopped.
  mustFail = assertionCases // typeCases;

in
{
  inherit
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
}
