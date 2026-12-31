# AI Agent Tools

Tools for setting up OpenCode and other AI tools to be run from within a podman
container so as to avoid polluting your workstation with npm and to restrict
the AI access to only the data for the task at hand.

This should also reduce the blast radius when things go horrible wrong with the
AI agents since they are not running directly on the host OS.

Before trying to build or run the container, be sure to setup the environment
needed by the container:

    $ ./setup-container-env.sh

## Setting Up Compose Providers

By default, `podman compose` will use `docker-compose` (if it is installed)
instead of `podman-compse` as the compose provider. When both `docker-compose`
and `podman-compose` are installed on your system and you want to force `podman
compose` to use the `podman-compose` engine, do the following:

    $ mkdir -p ~/.config/containers/containers.conf.d
    $ cat > ~/.config/containers/containers.conf.d/compose.conf <<EOF
    [engine]
    compose_providers = ["/usr/bin/podman-compose"]
    EOF

## Docker Data Storage

By default, docker is configured to use `/var/lib/docker` for data storage.
This is where it stores all images and volumes.

The docker compose file in this repository use a persistent volume for `ollama`
which will contain the pulled models.

Docker images and volumes can consume a significant about of disk space, so you
may want to consider moving the docker `data-root` configuration to another
disk if you are low on space on the partition where `/var/lib/docker` lives.

There are many resources on the internet which explain how to do this.

Podman stores the volumes in `~/.local/share/containers/storage/`.

## Ollama Containers and GPU Configuration

In order to be able to run models in the GPU, you need to install and configure
the NVidia Container Toolkit on the host.

[Installing the NVidia Container Toolkit](
https://docs.nvidia.com/datacenter/cloud-native/container-toolkit/latest/install-guide.html
)

Will need to ensure that the following is in your `/etc/docker/daemon.json`
file (but is only needed for Docker, not for Podman):

    {
      "runtimes": {
        "nvidia": {
          "path": "nvidia-container-runtime",
          "runtimeArgs": []
        }
      },
      "default-runtime": "nvidia"
    }

## Container Creation

To build the container image with podman compose:

    $ podman compose build

To force a rebuild of layers:

    $ podman compose build --no-cache

A convenience script to make it easier to do the build is provided:

    $ ./image-build.sh
    $ ./image-build.sh --no-cache

## Installation

Create a symlink in a directory in your `PATH` which points to the
`agent-container-run` script. For example, since `$HOME/bin` is in my `PATH`, I
usually do the following from the top level of this project directory:

    $ ln -s $PWD/agent-container-run $HOME/bin

## Running the Agent Container

The preferred way to run the agent container is with the following:

    $ cd <some-project-directory>
    $ agent-container-run

This will make the current working directory accessible within the container by
mapping it as a volume under `$HOME/workspace` inside the container. You will
be dropped into an interactive bash shell where you can run commands inside the
container.

From inside the container, you can start your preferred agent tool:

* `$ opencode`
* `$ cursor-agent`
* `$ claude`

### Alternate Methods of Running the Agent Container

To run the container:

    $ podman compose run --rm agents

To run the container mounting a specific project into the container onto the
`$HOME/workspace` inside the container:

    $ podman compose run --rm -v ${HOME}/proj/foo:${HOME}/workspace agents

Again, a convenience script to make it easier to run the containers is provided:

    $ ./image-run.sh

If you don't specify a volume to mount into the workspace, any work you do in
the container will be lost when you exit the container.

The following shows how to map a single project into the workspace in the
container:

    $ ./image-run.sh -v $HOME/proj/foo:$HOME/workdir

The following shows how to map multiple projects into the workspace in the
container:

    $ ./image-run.sh \
            -v $HOME/proj/foo:$HOME/workdir/foo \
            -v $HOME/proj/bar:$HOME/workdir/bar \

You can also map files instead of directories:

    $ ./image-run.sh \
            -v $HOME/proj/foo/README.md:$HOME/workdir/README.md \
            -v $HOME/proj/foo/data.json:$HOME/workdir/data.json \

### Connecting Running Container

Once you have start the `agents` container, you can make another connection to
it from another terminal with the following command:

    $ podman compose exec agents /bin/bash -l

## Running a local LLM

There are couple of ways to start the `ollama` container, but the following
works for me:

    $ podman compose run -P --rm ollama

The `-P` option is needed to map the 11434 ollama port into the host.

Convenience script for running ollama:

    $ ./ollama-run.sh

Once the `ollama` container is running, can directly connect to the container
from the host with:

    $ podman compose exec ollama bash -l

Convenience script for connecting to the running ollama container (extra
arguments can be passed via the command line):

    $ ./ollama-shell.sh

If you have `ollama` installed on the host, you can also use it connect to the
`ollama` server running in the container:

    $ ollama list

### Installing Models

Once connected, you will need to install some models for `ollama` to use by
running the following:

    $ ./ollama-pull-models.sh

### Using Models

Finally, you can run a model and enter prompts:

    $ ollama run <model>

## Using OpenCode

TBD
