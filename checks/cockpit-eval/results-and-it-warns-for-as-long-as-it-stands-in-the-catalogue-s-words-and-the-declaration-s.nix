# SPDX-License-Identifier: MIT OR Apache-2.0
{ warnsWith, acceptedEmptyStart }:
warnsWith "starts against an EMPTY `appdata`" (
  acceptedEmptyStart "the live volume already carries this backing"
)
&& warnsWith "the live volume already carries this backing" (
  acceptedEmptyStart "the live volume already carries this backing"
)
