#!/bin/bash
#
# Runs the ollama server in a docker container.
#
# Installation:
#
#   Put a symlink to the 'ollama-run.sh' script somewhere in your path.
#   Some examples, pick one that works for your setup on your system:
#
#       $ ln -s $PWD/ollama-run.sh $HOME/bin/
#       $ ln -s $PWD/ollama-run.sh $HOME/.local/bin/
#

SCRIPT_PATH="${BASH_SOURCE}"
while test -L "${SCRIPT_PATH}"
do
    SCRIPT_DIR="$(cd -P "$(dirname "${SCRIPT_PATH}")" >/dev/null 2>&1 && pwd)"
    SCRIPT_PATH="$(readlink "${SCRIPT_PATH}")"
    if [[ ${SCRIPT_PATH} != /* ]]
    then
        SCRIPT_PATH="${SCRIPT_DIR}/${SCRIPT_PATH}"
    fi
done
SCRIPT_PATH="$(readlink -f "${SCRIPT_PATH}")"
SCRIPT_DIR="$(cd -P "$(dirname -- "${SCRIPT_PATH}")" >/dev/null 2>&1 && pwd)"
cd "${SCRIPT_DIR}"

echo "PWD: $PWD"

set -x

podman compose --verbose -f compose.yaml run --service-ports --rm ollama "$@"
