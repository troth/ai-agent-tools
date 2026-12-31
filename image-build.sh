#!/bin/bash
#
# Build time image.
#
# TIP: Use `--no-cache` to force the rebuilding of all layers even if they
# have not changed.
#
# Use podman! Docker as root is not secure!
#

set -x
exec podman compose -f compose.yaml build "$@"
