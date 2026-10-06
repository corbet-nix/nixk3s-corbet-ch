# SPDX-License-Identifier: MIT OR Apache-2.0
# Plain constructor arguments preserve the consumer module fixed point.
{
  lib,
  catalogue,
  roots,
  root,
  normalisePort,
  mountsOfEntry,
  entryReadOnly,
  probeShapesOf,
  dropNulls,
}:
let
  imageOf =
    entry: w:
    if w.image != null then
      w.image
    else if (entry.image or null) != null && w.version != null then
      "${entry.image}:${w.version}"
    # The assertions below own both missing halves. Keep construction total so a consumer that
    # forces the generated app while collecting another assertion still reaches those sentences
    # instead of dying first while interpolating `null`.
    else
      "";

  portsOf = entry: lib.mapAttrs (_: normalisePort) entry.ports;

  # The split in one function: WHERE inside the container comes from the catalogue, WHAT BACKS IT
  # comes from the declaration, and neither side can supply the other's half.
  # The rendered volume's NAME defaults to the catalogue key unless the declaration says the live
  # object calls it something else. A root may resolve it instead when an established public state
  # key is semantic rather than a Kubernetes name; every rendered and guarded use goes through the
  # same resolver below.
  volumeNameOf = x: key: x.spec.volumeNameOf x key;

  # A declaration may keep several catalogue directories as subdirectories of ONE physical
  # backing. `sharedWith` names the catalogue key that owns that backing; it is deliberately a
  # single hop, so following it never becomes graph traversal during evaluation. Invalid targets
  # remain total here and are refused below with a useful sentence.
  sharedWithOf = w: key: w.state.${key}.sharedWith or null;
  backingKeyOf =
    w: key:
    let
      target = sharedWithOf w key;
    in
    if target != null && w.state ? ${target} && (sharedWithOf w target) == null then target else key;
  physicalStateKeys = w: lib.filter (key: sharedWithOf w key == null) (lib.attrNames w.state);
  renderedVolumeNameOf = x: key: volumeNameOf x (backingKeyOf x.w key);

  # KEYS BOTH SIDES KNOW ABOUT. The guard that catches a directory only one side has is a state
  # assertion; every use of the catalogue that indexes it BY A DECLARATION'S KEY must walk the
  # intersection instead, or it throws a missing-attribute error while the assertion written to
  # explain the mistake is still being collected -- and the author gets a crash where a sentence
  # was waiting for them.
  sharedStateKeys = entry: w: lib.filter (k: (entry.state or { }) ? ${k}) (lib.attrNames w.state);

  # WHICH BACKINGS THIS SOFTWARE ACCEPTS, when the catalogue has an opinion. Five are offered; a
  # database accepts two. `emptyDir` under a database is a directory that is discarded on exactly
  # the restart the state exists to survive, and offering it at all is offering a silent disaster
  # -- so a catalogue may name the subset it tolerates and the rest stop being expressible.
  #
  # The default is every backing, because a catalogue that has not thought about it should not be
  # narrowing anything by accident.
  allBackings = [
    "claim"
    "hostPath"
    "configMap"
    "secret"
    "emptyDir"
  ];

  backingsAllowed =
    entry: key:
    let
      e = entry.state.${key} or null;
    in
    if lib.isString e || e == null then allBackings else (e.backings or allBackings);

  backingChosen =
    backing:
    lib.head (
      lib.filter (b: b != null) [
        (if (backing.claim or null) != null then "claim" else null)
        (if (backing.hostPath or null) != null then "hostPath" else null)
        (if (backing.configMap or null) != null then "configMap" else null)
        (if (backing.secret or null) != null then "secret" else null)
        (if backing.emptyDir or false then "emptyDir" else null)
      ]
      ++ [ null ]
    );

  joinSubPath =
    outer: inner:
    if outer == null then
      inner
    else if inner == null then
      outer
    else
      "${outer}/${inner}";

  stateMountsFor =
    entry: w: key:
    let
      declaration = w.state.${key};
      ro = entryReadOnly entry.state.${key};
      ro' = if ro != null then ro else declaration.readOnly or false;
    in
    map (m: {
      inherit (m) mountPath;
      subPath = joinSubPath (declaration.subPath or null) (m.subPath or null);
      readOnly = m.readOnly or ro';
    }) (mountsOfEntry entry.state.${key});

  stateOf =
    x@{ entry, w, ... }:
    let
      known = sharedStateKeys entry w;
      roots = lib.filter (key: lib.elem key known) (physicalStateKeys w);
      membersOf =
        root:
        let
          members = lib.filter (key: backingKeyOf w key == root) known;
          orderOf =
            key:
            let
              order = w.state.${key}.mountOrder or null;
            in
            if order == null then 0 else order;
        in
        lib.sort (a: b: orderOf a < orderOf b) members;
    in
    lib.listToAttrs (
      map (
        root:
        let
          backing = w.state.${root};
          members = membersOf root;
          ms = lib.concatMap (stateMountsFor entry w) members;
          onePlainMount = lib.length ms == 1 && (lib.head ms).subPath == null;
        in
        lib.nameValuePair (volumeNameOf x root) (
          {
            claim = backing.claim or null;
            hostPath = backing.hostPath or null;
            hostPathType = backing.hostPathType or "Directory";
            configMap = backing.configMap or null;
            secret = backing.secret or null;
            emptyDir = backing.emptyDir or false;
            ownership = backing.ownership or "site-curated";
          }
          # `mountPath` and `mounts` are alternatives in the grammar, not a pair. A subPath needs
          # the list form even when there is only one mount.
          // (
            if onePlainMount then
              {
                mountPath = (lib.head ms).mountPath;
                readOnly = (lib.head ms).readOnly;
              }
            else
              { mounts = ms; }
          )
        )
      ) roots
    );

  # The same split, for probes. The catalogue decides WHICH probes exist and WHAT THEY ASK FOR —
  # the endpoint, the port, and how long one answer may take, which is a property of the software
  # answering. A declaration overrides the BUDGET: how often to ask and how many failures to
  # tolerate, which is how much slowness one cluster is willing to absorb. An unstated budget
  # field is the catalogue's, so a declaration states only what it is changing.
  probesOf =
    entry: w:
    lib.mapAttrs (
      kind: shape:
      let
        budget = w.probes.${kind} or null;
        take =
          field:
          if budget != null && budget.${field} != null then budget.${field} else shape.${field} or null;
      in
      dropNulls {
        port = entry.primaryPort;
        path = shape.path or null;
        periodSeconds = take "periodSeconds";
        failureThreshold = take "failureThreshold";
        timeoutSeconds = take "timeoutSeconds";
        initialDelaySeconds =
          if budget != null && budget.initialDelaySeconds != null then
            budget.initialDelaySeconds
          else
            shape.initialDelaySeconds or null;
      }
    ) (probeShapesOf entry);

  # HARDENING: the catalogue holds the CLASSES, the declaration holds one boolean saying whether
  # this deployment stamps them. Both halves are real. "This app needs no Linux capability and
  # never has to regain privilege" is true of the software wherever it runs; whether a given pod
  # CARRIES those fields is not, because a live object that predates them takes a rollout to
  # acquire them and some clusters enforce the same thing at admission instead.
  #
  # Every term restricts, and the mapping is lossy in that direction on purpose: there is no
  # spelling here for adding a capability or allowing escalation, so a catalogue entry cannot
  # widen a pod no matter what it says.
in
{
  inherit
    imageOf
    portsOf
    volumeNameOf
    sharedWithOf
    backingKeyOf
    physicalStateKeys
    renderedVolumeNameOf
    sharedStateKeys
    backingsAllowed
    backingChosen
    joinSubPath
    stateOf
    probesOf
    ;
}
