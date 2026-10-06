# SPDX-License-Identifier: MIT OR Apache-2.0
{ with', failsWith }:
failsWith "legacy state paths must be absolute: `config`" (with' {
  nixmulti.workers.agent.state.config.path = "relative/agent.conf";
})
