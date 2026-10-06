# SPDX-License-Identifier: MIT OR Apache-2.0
# Plain constructor arguments preserve the consumer module fixed point.
{
  platform,
  usesCommonOption,
  imageOf,
  portsOf,
  stateOf,
  probesOf,
  securityOf,
  resourcesOf,
  secretsOf,
  companionsOf,
  initOf,
  resourcesFrom,
  requiresEnvOf,
  selfEnvOf,
  identityOf,
  lib,
  namespace,
  catalogue,
  extend,
}:
let
  authorityOf = url: lib.head (lib.splitString "/" (lib.last (lib.splitString "://" url)));
  hostOf = url: lib.head (lib.splitString ":" (lib.last (lib.splitString "@" (authorityOf url))));

  digits = lib.stringToCharacters "0123456789";
  isAddress =
    url:
    let
      host = hostOf url;
    in
    # A bracketed authority is IPv6 and nothing else; the rest is the dotted-quad test, which needs
    # the dot as well as the digits -- a bare number is a name somebody is allowed to have.
    lib.hasPrefix "[" (authorityOf url)
    || (
      host != ""
      && lib.hasInfix "." host
      && lib.all (c: c == "." || lib.elem c digits) (lib.stringToCharacters host)
    );

  # Handed to the band model only when the consumer says it is part of the render: `origin` and
  # `slot` are ITS terms, and defining them into a render that does not declare them is an eval
  # error rather than a graceful no-op.
  addressingOf =
    w:
    lib.optionalAttrs (platform.origin != null) {
      origin = platform.origin;
      slot = w.slot or null;
    };

  renderNameOf = x: x.spec.nameOf x;

  mkApp =
    x:
    let
      inherit (x) entry w spec;
      namespace' = spec.namespaceOf x;
      project' = spec.projectOf x;
      createNamespace' = spec.createNamespaceOf x;
      base = {
        namespace = namespace';
        project = project';
        createNamespace = createNamespace';
        name = renderNameOf x;
        exposure = w.exposure or "internal";
        scaling = w.scaling or "always";
        adopt = w.adopt or false;
        image = imageOf entry w;
        ports = portsOf entry;
        state = if usesCommonOption spec "state" then stateOf x else { };
        secrets = if usesCommonOption spec "credentials" then secretsOf entry w else { };
        # ORDER IS THE POINT. The catalogue's own environment first, then the endpoints of the
        # services this one needs, then its own public URL, then whatever the declaration adds --
        # so a consumer can override any of it and nothing can override the consumer.
        env = (entry.env or { }) // requiresEnvOf entry w // selfEnvOf entry w // w.env;
        args = (entry.args or [ ]) ++ w.args;
        probes = probesOf entry w;
        security = securityOf entry w;
        resources = if usesCommonOption spec "resources" then resourcesOf w else resourcesFrom null;

        # THREE TERMS THE GRAMMAR HAS AND THIS FACTORY NEVER FORWARDED. Each is a fact about the
        # software, stated in a catalogue, that reached the grammar in some hand-written
        # translators and not others -- the exact failure this file exists to end, reproduced
        # inside it.
        #
        # `singleWriter` is the sharp one. A catalogue saying two copies of this must never run at
        # once, on software whose state is not a directory the grammar can see, renders a ROLLING
        # UPDATE without it: two processes briefly sharing a warm store, which is the hazard the
        # field was added to name. One repository in this family had exactly that, declared and
        # dropped, and was safe only where a node path happened to force Recreate anyway.
        command = entry.command or [ ];
        gpu = entry.gpu or false;
        singleWriter = entry.singleWriter or false;
      }
      // lib.optionalAttrs ((entry.init or [ ]) != [ ]) { init = initOf x; }
      // lib.optionalAttrs ((entry.companions or { }) != { }) { companions = companionsOf x; }
      // lib.optionalAttrs ((w.replicas or null) != null) { inherit (w) replicas; }
      // lib.optionalAttrs ((w.wake or null) != null) { inherit (w) wake; }
      // identityOf entry w
      // addressingOf w;
      extended = spec.extend (x // { app = base; });
    in
    # An extension may add domain fields but cannot change the identity/tenancy inputs that the
    # central collision and namespace-anchor guards reasoned about.
    extended
    // {
      name = renderNameOf x;
      namespace = namespace';
      project = project';
      createNamespace = createNamespace';
    };

  # A manifest delivery is one Application and a list of whole objects. Custom resources and
  # rendered Helm charts are intentionally the SAME kind here: nixidy does not interpret either
  # schema, and this factory must not pretend it can validate an operator's API version. The
  # Application still gets the two adoption-safe switches every surveyed translator repeated.
  mkManifestApplication =
    x:
    let
      base = {
        namespace = x.spec.namespaceOf x;
        project = x.spec.projectOf x;
        createNamespace = false;
        yamls = x.spec.manifestsOf x;
        syncPolicy.syncOptions.serverSideApply = true;
        compareOptions.serverSideDiff = true;
      };
      extended = x.spec.extendManifest (x // { application = base; });
    in
    # The direct Application's module key is already `nameOf`; it has no second name field. Its
    # tenancy and delivery-safety fields remain factory-owned after a domain extension.
    lib.recursiveUpdate extended {
      namespace = x.spec.namespaceOf x;
      project = x.spec.projectOf x;
      createNamespace = false;
      yamls = x.spec.manifestsOf x;
      syncPolicy.syncOptions.serverSideApply = true;
      compareOptions.serverSideDiff = true;
    };

  # ── Assertions ───────────────────────────────────────────────────────────────────────────────
  #
  # Every one of these refuses a declaration that would otherwise render something the author did
  # not mean. They are phrased as questions about the SPLIT: a half supplied without its other
  # half, or a half supplied for something that has none.

in
{
  inherit
    digits
    isAddress
    addressingOf
    renderNameOf
    mkApp
    mkManifestApplication
    ;
}
