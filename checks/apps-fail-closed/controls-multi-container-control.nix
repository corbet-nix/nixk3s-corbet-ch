# SPDX-License-Identifier: MIT OR Apache-2.0
{ companionImage, goodMulti }:
goodMulti
// {
  state.data = {
    claim = "example-data";
    mountPath = "/data";
  };
  state.cfg = {
    configMap = "example-config";
  };
  companions.web = {
    image = companionImage;
    ports.front = {
      number = 8081;
      servicePort = 8080;
    };
    mounts.data = [
      {
        mountPath = "/srv";
        readOnly = true;
      }
    ];
    mounts.cfg = [
      {
        mountPath = "/etc/front.conf";
        subPath = "front.conf";
        readOnly = true;
      }
    ];
    probes.readiness.port = "front";
    security.allowPrivilegeEscalation = false;
  };
  init = [
    {
      name = "example-step";
      image = companionImage;
      mounts.data = [ { mountPath = "/srv"; } ];
    }
  ];
  secrets.creds = {
    secret = "example-app-credentials";
    env.EXAMPLE_TOKEN = "token";
    containers = [
      "web"
      "example-control"
    ];
  };
}

# An identity resolved from the registry, in both spellings a real app uses,
# plus every restricting class at once.
