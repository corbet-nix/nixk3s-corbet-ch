# SPDX-License-Identifier: MIT OR Apache-2.0
{
  durable,
  stateType,
  secretType,
  probeOptions,
  resourceOptions,
  lib,
  config,
  name,
}:
{
  resources = resourceOptions;

  state = lib.mkOption {
    type = lib.types.attrsOf stateType;
    default = { };
    description = ''
      Volumes this app NEEDS, keyed by volume name. Each entry has exactly
      ONE of five backings — an existing claim (`claim`), a path on the node
      (`hostPath`), an existing ConfigMap (`configMap`), an existing Secret
      (`secret`), or a scratch directory (`emptyDir`). None of them is
      created here.

      Two of those five are DURABLE — the claim and the node path — and only
      those switch the Deployment to the `Recreate` strategy, because a
      single-writer volume plus a rolling update is a deadlock where the new
      pod waits for a volume the old pod will not release until the new one
      is ready. An app that is a single writer for some other reason says so
      with `singleWriter`.

      A VOLUME IS DECLARED ONCE HERE AND MOUNTED WHEREVER IT IS NEEDED:
      `mountPath` or `mounts` for the app's own container, and
      `companions.<name>.mounts` / `init[].mounts` for the rest. A volume no
      container in the pod reads is a typo, and fails eval.
    '';
  };

  secrets = lib.mkOption {
    type = lib.types.attrsOf secretType;
    default = { };
    description = ''
      Secrets this app NEEDS, keyed by a local name (the Secret's own name
      defaults to it). Each entry says how the app consumes it: whole-Secret
      `envFrom`, named keys as `env` variables, a `mountPath`, or several at
      once — but at least one, because a reference nothing consumes is a
      typo, not a declaration. `containers` says WHICH containers of the pod
      the environment forms reach; by default, the app's own.

      The app names a Secret; it never carries the content. Nothing in this
      vocabulary can express a secret's value, so a declaration is safe to
      publish even when the Secret it names is not.
    '';
  };

  probes = probeOptions;

  rendersService = lib.mkOption {
    type = lib.types.bool;
    readOnly = true;
    default = lib.any (p: p.publish) (
      lib.attrValues (config.ports // lib.concatMapAttrs (_: c: c.ports) config.companions)
    );
    defaultText = lib.literalExpression "whether any container publishes a port";
    description = ''
      Whether this app renders a Service. Read-only, and it exists so that
      the question has exactly ONE authority.

      "An app with ports" stopped being the same statement as "an app with
      an address" the moment a companion could hold the published port and
      a port could decline to be published. A sibling module that needs to
      know whether an app has an in-cluster address must read THIS rather
      than re-deriving it from `ports` — two derivations of one fact in two
      modules is a fact that drifts, and this one gates a slot.
    '';
  };

  adopt = lib.mkOption {
    type = lib.types.bool;
    default = false;
    description = ''
      Render this Application with server-side apply and server-side diff,
      for taking over objects that ALREADY EXIST in the cluster — applied
      by an addon, by kubectl, or by a hand-written manifest this
      declaration replaces.

      THE HAZARD THIS EXISTS FOR. A rendered spec is never byte-identical to
      the YAML it replaces: labels differ, fields this grammar sets appear,
      fields it does not set disappear. Argo CD sees a diff and acts on it —
      which for a stateless app is a rollout nobody notices, and for a
      stateful one is downtime, because durable `state` forces `Recreate`:
      the old pod stops before the new one starts. Server-side apply and
      diff shrink that diff to what genuinely changed instead of a
      client-side reconstruction of it, which is what makes an in-place
      adoption possible at all. It does not make the diff zero. Before
      flipping a live stateful app onto this grammar, render it, diff it
      against what is live, and decide knowingly.
    '';
  };

  raw = lib.mkOption {
    type = lib.types.listOf lib.types.str;
    default = [ ];
    description = ''
      YAML documents rendered alongside this app's objects and passed
      through: no typed options, no schema defaults injected, no scanning
      (they are re-serialized, so key ORDER is normalized — the content is
      not). THE ESCAPE HATCH, and on purpose — for the objects this
      vocabulary has no term
      for (a wake-front CR, a ConfigMap, an operator's CRD), because a
      grammar that cannot accommodate the awkward case is one people
      abandon at the first awkward case.

      Two things keep it honest rather than a hole. It is VISIBLE: every app
      using it warns at render, and `appPlatform.rawEscapeHatchApps` lists
      them, so "how much of this cluster is still untyped" has a number.
      And it is for WHOLE OBJECTS only — to change a field on something this
      module renders, define it on the object instead
      (`applications.<app>.resources...`), which keeps the change typed and
      checked. A second WORKLOAD is a whole object; a second CONTAINER is
      not, and has terms of its own (`companions`, `init`).
    '';
  };
}
