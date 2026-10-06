# SPDX-License-Identifier: MIT OR Apache-2.0
{ goodApp, companionImage }:
goodApp
// {
  state.data = {
    claim = "example-data";
    mountPath = "/data";
  };
  companions.web = {
    image = companionImage;
    mounts.data = [
      {
        mountPath = "/data";
        subPath = "../etc";
      }
    ];
  };
}

# A typo here silently withholds a credential, and the app fails later,
# further from the cause.
