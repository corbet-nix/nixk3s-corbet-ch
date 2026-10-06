# SPDX-License-Identifier: MIT OR Apache-2.0
{
  platform,
  stateEntries,
  nodePinned,
  containerMountViews,
  shadowedMounts,
  lib,
}:
let
  appWarnings = app: [
    {
      when = !(lib.hasInfix "@sha256:" app.image);
      message =
        "app `${app.name}` uses an unpinned image (`${app.image}`). Two syncs of an identical rendered "
        + "tree can then run different code, which is exactly what this spine exists to prevent.";
    }
    {
      when = nodePinned app && platform.hostPathNodeSelector == { };
      message =
        "app `${app.name}` keeps state on a node path, which pins it to the node holding that path, but "
        + "`nixk3s.appPlatform.hostPathNodeSelector` is unset so nothing says so. On one node this is "
        + "invisible; on two, the app can start on the wrong one against an empty directory.";
    }
    {
      when = nodePinned app && app.scaling == "always" && app.replicas > 1;
      message =
        "app `${app.name}` runs ${toString app.replicas} replicas on node-path state. They share one "
        + "directory with no coordination — which for anything that writes is corruption, not scale.";
    }
    {
      # W2. `ownership = "kubelet"` on a node path.
      when = lib.any (st: st.ownership == "kubelet" && st.hostPath != null) (stateEntries app);
      message =
        "app `${app.name}` lets the kubelet take ownership of a directory on the NODE. `fsGroup` makes "
        + "the kubelet recursively chown that tree on EVERY pod start, and a node path is usually "
        + "curated outside the cluster — this destroys ownership somebody set deliberately.";
    }
    {
      # W3.
      when = app.security.runAsNonRoot == true && app.identity == null;
      message =
        "app `${app.name}` refuses to run as root but names no identity. The kubelet rejects the pod at "
        + "admission unless the image's own USER is numeric and non-zero, and nothing in this "
        + "declaration says it is.";
    }
    {
      # W1, per container. Not hygiene: the parent mount COVERS the child, so
      # the child's contents are invisible to the process, silently.
      when = lib.any (v: shadowedMounts v.mounts != [ ]) (containerMountViews app);
      message =
        "app `${app.name}` emits a mount before the mount that covers it: "
        + lib.concatMapStringsSep "; " (
          v: "on `${v.cname}`, " + lib.concatStringsSep ", " (shadowedMounts v.mounts)
        ) (lib.filter (v: shadowedMounts v.mounts != [ ]) (containerMountViews app))
        + ". Mounts are emitted in attribute-name order, so the shallower one lands last and hides the "
        + "deeper one's contents from the process. Pin the order in the private overlay, or rename the "
        + "volume keys so the ancestor sorts first.";
    }
    {
      when = app.raw != [ ];
      message =
        "app `${app.name}` passes ${toString (lib.length app.raw)} verbatim manifest(s) through the escape "
        + "hatch. Nothing types or checks those, including the boundary this grammar otherwise enforces.";
    }
  ];

  # PER CONTAINER, so a companion cannot slip an unpinned image past a warning
  # that only ever looked at the app's own.
  companionWarnings =
    app:
    lib.mapAttrsToList (cn: c: {
      when = !(lib.hasInfix "@sha256:" c.image);
      message =
        "app `${app.name}` companion `${cn}` uses an unpinned image (`${c.image}`). Two syncs of an "
        + "identical rendered tree can then run different code, which is exactly what this spine exists "
        + "to prevent.";
    }) app.companions;

  initWarnings =
    app:
    map (c: {
      when = !(lib.hasInfix "@sha256:" c.image);
      message =
        "app `${app.name}` init container `${c.name}` uses an unpinned image (`${c.image}`). Two syncs of "
        + "an identical rendered tree can then run different code.";
    }) app.init;

  mkWarnings = app: appWarnings app ++ companionWarnings app ++ initWarnings app;

in
{
  inherit mkWarnings;
}
