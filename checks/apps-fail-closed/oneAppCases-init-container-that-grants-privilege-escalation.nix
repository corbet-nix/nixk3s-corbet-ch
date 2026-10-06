# SPDX-License-Identifier: MIT OR Apache-2.0
{ goodApp, companionImage }:
goodApp
// {
  init = [
    {
      name = "example-step";
      image = companionImage;
      security.allowPrivilegeEscalation = true;
    }
  ];
}

# `Recreate` serializes the ROLLOUT, not a replica count you asked for.
