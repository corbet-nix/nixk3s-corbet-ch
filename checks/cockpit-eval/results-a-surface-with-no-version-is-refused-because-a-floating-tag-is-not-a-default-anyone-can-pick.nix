# SPDX-License-Identifier: MIT OR Apache-2.0
{
  nixidy,
  mkEnvNoBandModel,
  rendersIn,
}:
!rendersIn mkEnvNoBandModel {
  nixidy.target.repository = "https://example.com/x.git";
  nixidy.target.branch = "main";
  nixk3s.cockpit.surfaces.x = {
    face = "homarr";
    namespace = "example-cockpit";
  };
}
