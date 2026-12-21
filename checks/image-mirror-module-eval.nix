# SPDX-License-Identifier: MIT OR Apache-2.0
{
  pkgs,
  lib,
  system,
  imageMirrorModule,
}:

let
  baseStub = {
    fileSystems."/" = {
      device = "nodev";
      fsType = "tmpfs";
    };
    boot.loader.grub = {
      enable = true;
      devices = [ "nodev" ];
    };
    networking.hostName = "example-node";
    system.stateVersion = "25.05";
  };

  evalSystem =
    extraModule:
    lib.nixosSystem {
      inherit system;
      modules = [
        imageMirrorModule
        baseStub
        extraModule
      ];
    };

  disabled = evalSystem {
    nixk3s.imageMirror.enable = false;
  };

  enabledHttpsAuth = evalSystem {
    nixk3s.imageMirror = {
      enable = true;
      host = "mirror.example.invalid";
      port = 5000;
      scheme = "https";
      address = "198.51.100.10";
      caPem = "example-ca-bundle\n";
      user = "reader";
      tokenFile = "/tmp/nixk3s-mirror-auth/token";
      registries = [
        "docker.io"
        "ghcr.io"
      ];
      certsDir = "/tmp/nixk3s-mirror-auth/certs.d";
      containerdSocket = "/tmp/nixk3s-mirror-auth/containerd.sock";
      waitAttempts = 2;
      waitIntervalSeconds = 1;
    };
  };

  enabledHttpNoAuth = evalSystem {
    nixk3s.imageMirror = {
      enable = true;
      scheme = "http";
      host = "198.51.100.20";
      address = null;
      caPem = null;
      tokenFile = null;
      registries = [ "quay.io" ];
      certsDir = "/tmp/nixk3s-mirror-noauth/certs.d";
      containerdSocket = "/tmp/nixk3s-mirror-noauth/containerd.sock";
      waitAttempts = 1;
      waitIntervalSeconds = 1;
    };
  };

  emptyHost = evalSystem {
    nixk3s.imageMirror = {
      enable = true;
      host = "";
    };
  };

  emptyRegistries = evalSystem {
    nixk3s.imageMirror = {
      enable = true;
      host = "mirror.example.invalid";
      registries = [ ];
    };
  };

  slashedRegistry = evalSystem {
    nixk3s.imageMirror = {
      enable = true;
      host = "mirror.example.invalid";
      registries = [ "ghcr.io/bad" ];
    };
  };

  emptyUser = evalSystem {
    nixk3s.imageMirror = {
      enable = true;
      host = "mirror.example.invalid";
      tokenFile = "/tmp/token";
      user = "";
    };
  };

  relativeCertsDir = evalSystem {
    nixk3s.imageMirror = {
      enable = true;
      host = "mirror.example.invalid";
      certsDir = "relative/certs.d";
    };
  };

  hasFailedAssertion =
    sys: needle: lib.any (a: (!a.assertion) && lib.hasInfix needle a.message) sys.config.assertions;
in
assert !(disabled.config.systemd.services ? k3s-image-mirror);
assert !(disabled.config.networking.hosts ? "198.51.100.10");
assert enabledHttpsAuth.config.networking.hosts."198.51.100.10" == [ "mirror.example.invalid" ];
assert enabledHttpsAuth.config.systemd.services.k3s-image-mirror.after == [ "k3s.service" ];
assert enabledHttpsAuth.config.systemd.services.k3s-image-mirror.partOf == [ "k3s.service" ];
assert enabledHttpsAuth.config.systemd.services.k3s-image-mirror.serviceConfig.Type == "oneshot";
assert
  enabledHttpsAuth.config.systemd.services.k3s-image-mirror.serviceConfig.RemainAfterExit == true;
assert hasFailedAssertion emptyHost "nixk3s.imageMirror.host";
assert hasFailedAssertion emptyRegistries "nixk3s.imageMirror.registries";
assert hasFailedAssertion slashedRegistry "nixk3s.imageMirror.registries";
assert hasFailedAssertion emptyUser "nixk3s.imageMirror.user";
assert hasFailedAssertion relativeCertsDir "nixk3s.imageMirror.certsDir";
pkgs.runCommand "nixk3s-image-mirror-module-eval"
  {
    nativeBuildInputs = [
      pkgs.python3
      pkgs.coreutils
      pkgs.gnugrep
    ];
    execStartAuth = enabledHttpsAuth.config.systemd.services.k3s-image-mirror.serviceConfig.ExecStart;
    execStartNoAuth =
      enabledHttpNoAuth.config.systemd.services.k3s-image-mirror.serviceConfig.ExecStart;
  }
  ''
    set -eu
    python3 - <<'PY'
    import os
    import socket
    for path in [
        "/tmp/nixk3s-mirror-auth/containerd.sock",
        "/tmp/nixk3s-mirror-noauth/containerd.sock",
    ]:
        os.makedirs(os.path.dirname(path), exist_ok=True)
        if os.path.lexists(path):
            os.unlink(path)
        s = socket.socket(socket.AF_UNIX)
        s.bind(path)
        s.close()
    PY
    mkdir -p /tmp/nixk3s-mirror-auth
    printf 'test-%s' 'value' > /tmp/nixk3s-mirror-auth/token

    "$execStartAuth"

    docker_toml=/tmp/nixk3s-mirror-auth/certs.d/docker.io/hosts.toml
    ghcr_toml=/tmp/nixk3s-mirror-auth/certs.d/ghcr.io/hosts.toml
    grep -qF 'server = "https://registry-1.docker.io"' "$docker_toml"
    grep -qF '[host."https://mirror.example.invalid:5000/v2/docker.io"]' "$docker_toml"
    grep -qF 'override_path = true' "$docker_toml"
    grep -qF 'ca = "/nix/store/' "$docker_toml"
    expected_auth=$(printf '%s:%s' 'reader' 'test-value' | base64 -w0)
    grep -qF "Authorization = \"Basic $expected_auth\"" "$docker_toml"
    test "$(stat -c %a "$docker_toml")" = "600"

    grep -qF 'server = "https://ghcr.io"' "$ghcr_toml"
    grep -qF '[host."https://mirror.example.invalid:5000/v2/ghcr.io"]' "$ghcr_toml"

    "$execStartNoAuth"

    quay_toml=/tmp/nixk3s-mirror-noauth/certs.d/quay.io/hosts.toml
    grep -qF '[host."http://198.51.100.20:5000/v2/quay.io"]' "$quay_toml"
    if grep -q 'Authorization' "$quay_toml"; then
      echo "unexpected Authorization in no-auth hosts.toml" >&2
      exit 1
    fi
    if grep -q 'ca = ' "$quay_toml"; then
      echo "unexpected ca line in no-auth hosts.toml" >&2
      exit 1
    fi

    rm -f /tmp/nixk3s-mirror-noauth/containerd.sock
    if "$execStartNoAuth"; then
      echo "expected failure when containerd socket is missing" >&2
      exit 1
    fi

    printf 'ok\n' > "$out"
  ''
