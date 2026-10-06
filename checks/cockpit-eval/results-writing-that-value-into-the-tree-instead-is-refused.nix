# SPDX-License-Identifier: MIT OR Apache-2.0
{ with', failsWith }:
failsWith "as a plain value" (with' {
  nixk3s.cockpit.surfaces.example-portal.env.SECRET_ENCRYPTION_KEY = "example-placeholder";
})
