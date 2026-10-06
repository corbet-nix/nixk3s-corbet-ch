# SPDX-License-Identifier: MIT OR Apache-2.0
{
  cfg,
  platform,
  tenancy,
  portType,
  companionType,
  initType,
  lib,
  config,
  name,
}:
{
  enable = lib.mkOption {
    type = lib.types.bool;
    default = true;
    description = ''
      Whether to render this app. Declaring the attribute is declaring the
      app, so this defaults to true; set false to park a declaration
      without rendering it.
    '';
  };

  name = lib.mkOption {
    type = lib.types.str;
    default = name;
    description = "Name of the app, its objects, its own container, and its Argo CD Application.";
  };

  namespace = lib.mkOption {
    type = lib.types.str;
    default = name;
    description = "Namespace this app lands in.";
  };

  createNamespace = lib.mkOption {
    type = lib.types.bool;
    default = false;
    description = ''
      Whether this app creates its namespace. Defaults to false: a
      namespace usually outlives any one app in it, and where it does, the
      right owner is the tenancy layer that anchors it (see the tenancy
      module's `namespaces`), not whichever workload arrived first.

      A namespace created here is ALWAYS stamped
      `argocd.argoproj.io/sync-options: Prune=false`, and there is no
      option to turn that off — see the lesson at the top of this file.
    '';
  };

  project = lib.mkOption {
    type = lib.types.str;
    default = platform.defaultProject;
    defaultText = lib.literalExpression "config.nixk3s.appPlatform.defaultProject";
    description = ''
      Argo CD AppProject this app's Application belongs to. When the
      tenancy module is part of the same render, `namespace` must appear in
      this project's `destinationNamespaces` or eval fails — an Application
      outside its project's destinations is refused wholesale by Argo CD.
    '';
  };

  image = lib.mkOption {
    type = lib.types.str;
    description = ''
      Container image for the app's OWN container. PIN IT BY DIGEST
      (`registry/name:tag@sha256:<digest>`): a tag is a moving target, and
      a GitOps tree whose rendered manifests are identical across two syncs
      that produce different running code is a tree that cannot be audited.
      A tag-only image renders fine and warns.
    '';
  };

  command = lib.mkOption {
    type = lib.types.listOf lib.types.str;
    default = [ ];
    description = "Container entrypoint override. Empty means the image's own.";
  };

  args = lib.mkOption {
    type = lib.types.listOf lib.types.str;
    default = [ ];
    description = "Arguments to the entrypoint.";
  };

  env = lib.mkOption {
    type = lib.types.attrsOf lib.types.str;
    default = { };
    description = ''
      Plain environment variables. PLAIN is the operative word: a secret
      belongs in `secrets` (a rendered manifest is committed to git in this
      spine), and an address belongs to whatever allocates addresses —
      values are scanned for IP literals and rejected, so a fleet fact
      cannot enter through the one free-text field.
    '';
  };

  ports = lib.mkOption {
    type = lib.types.attrsOf portType;
    default = { };
    description = ''
      Named ports the app's OWN container listens on. The attribute name is
      the port name used by the Service and by this container's probes, and
      it must be unique across the whole pod. A pod none of whose ports are
      published renders no Service at all.
    '';
  };

  companions = lib.mkOption {
    type = lib.types.attrsOf companionType;
    default = { };
    example = lib.literalExpression ''
      {
        web = {
          image = "registry.example.com/example/web:1.2.3@sha256:...";
          ports.http = { number = 8080; servicePort = 80; };
          mounts.html = [ { mountPath = "/srv/www"; readOnly = true; } ];
          mounts.web-conf = [ { mountPath = "/etc/web/web.conf"; subPath = "web.conf"; } ];
          probes.readiness = { port = "http"; path = "/healthz"; };
        };
      }
    '';
    description = ''
      Other containers in THIS APP'S POD, running beside the app's own for
      the pod's whole life. Keyed by container name.

      A COMPANION IS NOT A WORKLOAD, and cannot become one. Nothing here
      renders a second Deployment, a second Service, or any object carrying
      a `spec.selector`. That matters more than it sounds: a selector is
      IMMUTABLE, so a grammar-generated one applied to a live object is a
      rejected apply and a permanently SyncFailed Application, not a
      rollout. A companion is a change to a pod TEMPLATE, which is mutable,
      which is what a rollout is.

      THE APP IS STILL ITS OWN CONTAINER. `image`, `command`, `args`, `env`,
      `ports`, `probes`, `resources`, `security`, `state`, `secrets`,
      `identity` and `gpu` at the app level keep meaning exactly what they
      mean with no companions declared, and describe the app's own
      container. A companion states the same kinds of thing about itself,
      in the same words, and nothing else.

      WHAT A POD IS FOR, so this does not become the place two applications
      get stapled together: containers in one pod share a network
      namespace, share volumes, and start, stop and move as one unit. That
      is right for a web front in front of an application, a push service
      reading the application's own directory, a metrics exporter. It is
      wrong for a cache, a database or a queue — those restart and scale on
      their own schedule, they are separate workloads that happen to be used
      by this one, and they belong on their own objects as typed resources
      on this same Application.

      WHAT A COMPANION MAY NOT DECLARE, and why: no `gpu` (the device is
      claimed once, by the process that uses it), no `identity` (an identity
      is a POD property here — per-container uids are how two containers
      sharing one volume end up unable to read each other's files, and a
      container uid the pod does not have is a grant), no `state` (a volume
      belongs to the pod, so it is declared on the app and MOUNTED here),
      and no `exposure`, `scaling`, `replicas` or `adopt` (properties of a
      workload, and a companion is not one).

      ORDER IS THE ATTRIBUTE SORT, and is deliberately not a term. Position
      carries no meaning to Kubernetes for a container that runs for the
      pod's life, so reproducing a hand-written order is an ADOPTION
      artifact with a known end date, exactly like `env` order. Declaring a
      companion on a live app therefore reorders its container list unless
      the live order happens to be alphabetical — which for a `Recreate` app
      is a stop-then-start for no behaviour change. Render it, diff it, and
      pin the order in the private overlay before the first sync. (`init` is
      the opposite case and IS ordered — see there.)
    '';
  };

  init = lib.mkOption {
    type = lib.types.listOf initType;
    default = [ ];
    example = lib.literalExpression ''
      [ { name = "assert-config";
          image = "registry.example.com/example/app:1.2.3@sha256:...";
          command = [ "sh" "-c" ];
          args = [ "test -s /cfg/identity || exit 1" ];
          mounts.cfg = [ { mountPath = "/cfg/identity"; subPath = "identity"; readOnly = true; } ];
        } ]
    '';
    description = ''
      Containers that must run to completion, IN THIS ORDER, before any of
      the app's containers start.

      A LIST, not an attrset, and that is the whole reason this is a term
      rather than a typed-merge line. Init order is SEMANTIC — the kubelet
      runs them one after another — while an attrset-keyed list renders in
      ATTRIBUTE-NAME order unless every element carries an internal priority
      field. So an attrset-shaped init term silently reverses any sequence
      that is not alphabetical. The render turns this list into the schema's
      own list form, which stamps the positions and keeps each container's
      plain NAME as its merge key, so a private overlay that also defines
      that container merges with it rather than adding a duplicate.

      THE CASE THIS EXISTS FOR is NOT "wait for the database". A bare wait —
      a tiny image, a loop on a TCP port, no volumes, no secrets — is
      genuinely nothing this grammar owns, and it should stay the
      typed-merge line the module header names it as. This term exists for
      the OTHER kind: an init container that mounts the app's OWN volumes or
      runs the app's OWN image. A guard that refuses to start when a
      credential is missing, a fixup that walks the whole data tree, a
      first-boot seed. Written in an overlay those restate, by hand, a mount
      key this grammar mints and an image string this grammar already holds
      — which is a second copy nothing keeps in step, and a mount that
      silently stops landing the day the volume is renamed.

      AN INIT CONTAINER DECLARES NO PORTS AND NO PROBES, and they are not in
      the type: the API server rejects a readiness probe on a non-restartable
      init container, and a port on a process that has already exited is a
      fact about nothing.

      ADOPTING THIS TERM MEANS MOVING ALL OF THE APP'S INIT CONTAINERS INTO
      IT, in the same commit. The grammar cannot see a private
      `initContainers` overlay, and one left behind does not append — it
      lands at its own alphabetical position among the grammar's ordered
      ones and interleaves.

      There is deliberately no `dependsOn`. It would have to SYNTHESIZE a
      container, which means a public module choosing an image; the wait
      semantics genuinely differ per app; and a term that only knows how to
      wait on a TCP port is one people route around at the first awkward
      case. An init container's image is a parameter, and that is the
      difference.
    '';
  };

}
