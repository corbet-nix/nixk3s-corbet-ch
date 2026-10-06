# SPDX-License-Identifier: MIT OR Apache-2.0
{ lib, config }:
let
  cfg = config.nixk3s.apps;
  platform = config.nixk3s.appPlatform;

  # The tenancy module is a SIBLING, not a dependency: this grammar renders
  # perfectly well without it (a consumer may govern projects some other way).
  # When it IS present in the same render, lesson 1 above becomes checkable, so
  # we check it. `or null` keeps the reference legal when the option does not
  # exist at all.
  tenancy = config.nixk3s.tenancy or null;
  tenancyActive = tenancy != null && tenancy.enable;

  # Argo CD's built-in project allows every destination, so it is the one
  # project the interlock cannot (and need not) check against.
  builtinProject = "default";

  ## ---------------------------------------------------------------------
  ## Address-literal guard (the public boundary, enforced rather than asked
  ## for). Nix has no substring regex search, so `builtins.split` does the
  ## work: it returns the capture lists of every match interleaved with the
  ## unmatched text, and capture 1 of each match is the literal we care about.
  ## ---------------------------------------------------------------------

  # Addresses that are facts about a container, not about a network: bind-any,
  # loopback, and the unspecified address. Rejecting these would break ordinary
  # `HOST=0.0.0.0` configuration for no privacy gain.
  localAddresses = [
    "0.0.0.0"
    "127.0.0.1"
    "::1"
    "::"
  ];

  ipv4Literals =
    s:
    lib.filter (m: !(lib.elem m localAddresses)) (
      map builtins.head (lib.filter builtins.isList (builtins.split "(([0-9]{1,3}[.]){3}[0-9]{1,3})" s))
    );

  # Tokens that could be an IPv6 literal are the maximal runs of hex digits and
  # colons; a token counts as an address if it is either compressed (contains
  # `::` and at least one hex digit) or a full eight-group form. Anything else
  # — a digest, a timestamp, a version — is left alone.
  ipv6Literals =
    s:
    let
      tokens = lib.filter lib.isString (builtins.split "[^0-9a-fA-F:]+" s);
      looksIpv6 =
        t:
        (
          builtins.match "[0-9a-fA-F:]*::[0-9a-fA-F:]*" t != null
          && builtins.match ".*[0-9a-fA-F].*" t != null
        )
        || builtins.match "([0-9a-fA-F]{1,4}:){7}[0-9a-fA-F]{1,4}" t != null;
    in
    lib.filter (t: looksIpv6 t && !(lib.elem t localAddresses)) tokens;

  addressLiterals = s: ipv4Literals s ++ ipv6Literals s;

  # An image reference is scanned only across its REGISTRY component — the part
  # before the first `/`. That is the only place an address can appear in an
  # image reference, and scanning the whole string would reject a legitimate
  # four-component version tag as if it were a dotted quad.
  imageRegistry = image: lib.head (lib.splitString "/" image);

  # The free-text surface of ONE container, paired with where it came from, so
  # a rejection can name the exact field instead of just the app. Every
  # container in the pod has the same four fields, so they are scanned by the
  # same function — a companion that could smuggle an address past a guard
  # which only ever looked at the app's own container would be a hole opened by
  # this extension and left open.
  freeText =
    prefix: c:
    [
      {
        where = "${prefix}image";
        value = imageRegistry c.image;
      }
    ]
    ++ lib.mapAttrsToList (k: v: {
      where = "${prefix}env.${k}";
      value = v;
    }) c.env
    ++ lib.imap0 (i: v: {
      where = "${prefix}command[${toString i}]";
      value = v;
    }) c.command
    ++ lib.imap0 (i: v: {
      where = "${prefix}args[${toString i}]";
      value = v;
    }) c.args;

  # Every free-text value on one app. `raw` is deliberately absent: see the
  # escape-hatch note in the header.
  scannedStrings =
    app:
    freeText "" app
    ++ lib.concatLists (lib.mapAttrsToList (cn: c: freeText "companions.${cn}." c) app.companions)
    ++ lib.concatLists (lib.imap0 (i: c: freeText "init[${toString i}]." c) app.init);

  offendingStrings = app: lib.filter (s: addressLiterals s.value != [ ]) (scannedStrings app);

  ## ---------------------------------------------------------------------
  ## Derived facts
  ## ---------------------------------------------------------------------

in
{
  inherit
    cfg
    platform
    tenancy
    tenancyActive
    builtinProject
    addressLiterals
    offendingStrings
    ;
}
