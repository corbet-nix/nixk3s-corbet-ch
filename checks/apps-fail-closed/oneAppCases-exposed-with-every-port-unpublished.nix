# SPDX-License-Identifier: MIT OR Apache-2.0
{ goodApp }:
goodApp
// {
  exposure = "public";
  ports.http = {
    number = 8080;
    publish = false;
  };
}

# And the same discarded-value shape one more time: `mkService` is the only
# reader of `servicePort`, and it no longer runs for an app that publishes
# nothing — so without a guard this value is never even type-checked.
