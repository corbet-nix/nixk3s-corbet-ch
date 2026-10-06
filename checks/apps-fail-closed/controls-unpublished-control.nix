# SPDX-License-Identifier: MIT OR Apache-2.0
{ goodApp, renders }:
goodApp
// {
  ports.metrics = {
    number = 9100;
    publish = false;
  };
}

# And the mirror: an app with no ports of its own whose companion holds the
# published one. It renders a Service; the app container never does.
