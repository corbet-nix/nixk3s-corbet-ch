# SPDX-License-Identifier: MIT OR Apache-2.0
{ goodApp, renders }:
goodApp
// {
  identity = "root";
}

# An app that declares a real port and publishes none of it renders no
# Service, and is therefore legal with `exposure = "internal"`. Without this
# control, "exposed-with-every-port-unpublished was refused" would read as
# proof of a guard when it might only mean `publish` breaks everything.
