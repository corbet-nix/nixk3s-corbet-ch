# SPDX-License-Identifier: MIT OR Apache-2.0
{ goodApp }:
goodApp
// {
  scaling = "scale-to-zero";
  replicas = "two";
}

# `itemsOf` reads `items` on the two KEYED branches of the backing chain.
# This case sits on a backing that does have keys, so the projection itself
# is legal and only the type is wrong.
