# SPDX-License-Identifier: MIT OR Apache-2.0
{
  mkDeployment,
  mkService,
  mkNamespace,
  mkAssertions,
  mkWarnings,
  lib,
}:
let
  mkApplication = app: {
    inherit (app)
      name
      namespace
      createNamespace
      project
      ;

    resources = {
      deployments.${app.name} = mkDeployment app;
      services.${app.name} = lib.mkIf app.rendersService (mkService app);
      namespaces.${app.namespace} = lib.mkIf app.createNamespace (mkNamespace app);
    };

    yamls = app.raw;

    # Adoption of objects something else already applied: server-side apply and
    # diff, so Argo compares against what the API server actually holds.
    syncPolicy.syncOptions.serverSideApply = lib.mkIf app.adopt true;
    compareOptions.serverSideDiff = lib.mkIf app.adopt true;

    # The wake front owns the replica count of a sleeping app; without this,
    # every sync resets it to whatever the manifest says and the app is woken
    # and re-slept by its own GitOps controller.
    ignoreDifferences = lib.mkIf (app.scaling == "scale-to-zero") {
      Deployment = {
        group = "apps";
        name = app.name;
        namespace = app.namespace;
        jsonPointers = [ "/spec/replicas" ];
      };
    };

    assertions = mkAssertions app;
    warnings = mkWarnings app;
  };
in
{
  inherit mkApplication;
}
