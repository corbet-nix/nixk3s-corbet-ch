# SPDX-License-Identifier: MIT OR Apache-2.0
{ goodApp }:
goodApp
// {
  singleWriter = true;
  replicas = 2;
}

## -------------------------------------------------------------------
## The pod, now that it may hold more than one container
## -------------------------------------------------------------------

# The API server refuses such a pod, and inside an attrset the collision is
# invisible: one of them simply does not exist.
