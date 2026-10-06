# SPDX-License-Identifier: MIT OR Apache-2.0
{ lib, config }:
let
  portType = lib.types.submodule {
    options = {
      number = lib.mkOption {
        type = lib.types.port;
        description = ''
          Port the container listens on. A container-side number, which is a
          property of the software, not of any network — the one kind of number
          this grammar does accept.
        '';
      };

      protocol = lib.mkOption {
        type = lib.types.enum [
          "TCP"
          "UDP"
          "SCTP"
        ];
        default = "TCP";
        description = "IP protocol for this port.";
      };

      servicePort = lib.mkOption {
        type = lib.types.nullOr lib.types.port;
        default = null;
        description = ''
          Port the SERVICE publishes, when it differs from the port the
          container listens on. `null` (the default) publishes the container's
          own number, which is right for almost every app and is what this
          grammar has always rendered.

          Still a container/API-side number and never an address: the Service
          is still `ClusterIP`, and nothing here reaches `nodePort`,
          `externalIPs` or `loadBalancerIP`. It exists because "the Service
          always publishes the container's port" was an ASSUMPTION, not a rule
          — an app reached on 80 whose process listens on 8080 currently
          renders a Service nobody can use.

          `targetPort` still renders the port NAME. A live object holding a
          numeric targetPort is an adoption seam, suppressed in the private
          overlay, not a gap in this vocabulary.
        '';
      };

      publish = lib.mkOption {
        type = lib.types.bool;
        default = true;
        description = ''
          Whether the Service publishes this port. `true` (the default) is what
          this grammar has always done for every declared port, and is right for
          every single-process app.

          Set it false for a port that is REAL — a container genuinely listens
          on it and the containerPort belongs in the manifest — but that nothing
          outside the pod should reach: the application socket a co-located web
          server talks to over loopback, a metrics port with no scraper.
          Dropping the port from `ports` instead would be a lie about the
          container; publishing it would be an address the app never asked for,
          and a Service pointed at a FastCGI socket is an app that runs and is
          unreachable.

          An app whose ports ALL go unpublished renders no Service at all,
          exactly like an app with no ports, and is therefore not asked for a
          slot.
        '';
      };
    };
  };

  # WHERE a volume lands inside a container. Split from `state` because a
  # volume and a mount are different things, and real apps mount ONE volume at
  # four to six paths.
  mountType = lib.types.submodule {
    options = {
      mountPath = lib.mkOption {
        type = lib.types.str;
        description = ''
          Absolute path INSIDE the container for this mount — a
          container-internal fact, exactly like `state.<name>.mountPath`.
        '';
      };

      subPath = lib.mkOption {
        type = lib.types.nullOr lib.types.str;
        default = null;
        example = "config";
        description = ''
          Path WITHIN the volume to mount here, instead of the whole volume.
          Container-internal and RELATIVE by definition: an absolute value, or
          one containing `..`, fails eval — the kubelet refuses both, and an
          absolute one is almost always a `mountPath` written in the wrong
          field.

          This is the term that lets one curated directory appear as the four
          or five places an image insists on, and that drops one key of a
          ConfigMap onto an exact filename instead of mounting a directory over
          the one it lands in.
        '';
      };

      readOnly = lib.mkOption {
        type = lib.types.bool;
        default = false;
        description = "Mount read-only. ORed with the volume's own `readOnly`.";
      };
    };
  };

in
{
  inherit portType mountType;
}
