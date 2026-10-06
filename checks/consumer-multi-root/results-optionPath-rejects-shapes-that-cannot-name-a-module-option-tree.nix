# SPDX-License-Identifier: MIT OR Apache-2.0
{ rejectsOptionPath }:
rejectsOptionPath "nixinvalidpath"
&& rejectsOptionPath [ ]
&& rejectsOptionPath [
  "nixinvalidpath"
  ""
]
&& rejectsOptionPath [
  "nixinvalidpath"
  1
]
