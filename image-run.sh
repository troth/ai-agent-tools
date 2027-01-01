#!/bin/bash
#
# Runs then container.
#
# Useful additional options to pass:
#
#   -f docker-compose-vim-cfg.yaml
#
# You can pass multiple compose files to stack things.
#
# Use volumes to mount directories or files into the container to allow the AI
# agents to access them (by default the container has no access to files on the
# host os, you need to specify what is available in the container).
#
#   -v $HOME/projects/foo:$HOME/workdir/foo
#
# Volumes can also be defined in the compose files for cases where you want
# multiple directories or files accessible within the container. Especially
# useful when the paths are long and you don't want to type them repeatedly.
#

PRIMARY_COMPOSE="compose.yaml"

# These args must come before the `run` command in the docker compose command.
COMPOSE_ARGS=()

shopt -s nullglob
COMPOSE_FILES=(
    compose.yaml.d/*.yaml
    compose.yaml.d/*.yml
)
shopt -u nullglob

for yaml in "${COMPOSE_FILES[@]}"
do
    COMPOSE_ARGS+=( -f ${yaml} )
done

# These args must come after the `run` command.
RUN_ARGS=(
    --rm

    # This is set automatically by podman-compose, but is not actually a valid
    # option for the main command or any subcommands.
    # --interactive
)

while test -n "$1"
do
    arg="$1"
    case "$arg" in
        -f)
            COMPOSE_ARGS+=( "${arg}" "${2:?}" )
            shift
            ;;
        --remote)
            PRIMARY_COMPOSE="compose-remote.yaml"
            ;;
        *)
            RUN_ARGS+=( "${arg}" )
            ;;
    esac
    shift
done

# Use podman! Docker as root is not secure!

set -x
exec podman compose --verbose -f "${PRIMARY_COMPOSE}" \
    "${COMPOSE_ARGS[@]}" run "${RUN_ARGS[@]}" agents
