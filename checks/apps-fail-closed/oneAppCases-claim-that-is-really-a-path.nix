# SPDX-License-Identifier: MIT OR Apache-2.0
{ goodApp }:
goodApp
// {
  state.data = {
    claim = "/example/pool/appdata/example-app";
    mountPath = "/data";
  };
}

# State needs exactly one backing — neither is not storage, and both is two
# answers to a question with one answer.
