# Remote Ollama Tunnel: `network_mode` Notes & the "no logs from conmon" Investigation

Companion notes for `compose-remote.yaml` (project `ai-tools-remote`), which runs the
`agents` container against a remote Ollama server through an SSH tunnel container
(`ollama`, built from `Containerfile.tunnel`, running `ssh ollama-tunnel`).

## Topology

```
host (rootless podman, Debian trixie)
 ├── ai-tools-remote_ollama_1   tunnel container: ssh LocalForward 0.0.0.0:11434
 │                                 -> 127.0.0.1:11434 on the remote Ollama host
 └── ai-tools_agents_tmpNNNN    agents container: interactive AI session
```

Two network layouts are possible for the `agents` container:

1. **Bridge** (`networks: [egress]`): agents gets its own netns on the `egress`
   bridge and reaches the tunnel via the Compose DNS alias `ollama`
   (i.e. `http://ollama:11434`).
2. **Shared netns** (`network_mode: "service:ollama"`): agents has no network
   namespace of its own and shares the tunnel container's.

## How `network_mode: "service:ollama"` is supposed to work

`network_mode: "service:X"` tells Compose **not** to create a network namespace
for this service. Instead the container shares the network namespace of service
`X` — the equivalent of `podman run --net container:<X>`.
podman-compose translates it to `--network=container:<project>_<service>_1`.

Consequences:

- One shared network stack: same interfaces, same IP address, same routing
  table. There is no second container IP.
- `localhost`/`127.0.0.1` inside `agents` **is** the tunnel container's
  loopback. Any port the tunnel container listens on — including ports bound
  only to `127.0.0.1` inside it — is reachable from `agents`.
- Compose DNS names between the pair stop being meaningful (they talk over
  loopback). Inside the shared namespace, the remote Ollama appears at
  `127.0.0.1:11434`.

Why this layout exists: if the SSH tunnel bound **only** to `127.0.0.1` inside
the tunnel container, bridge networking could not reach it at all — bridge
routing only delivers traffic to a container's `eth0` address, never to another
container's loopback. Sharing the namespace solves that. (In the current
`ssh/ssh_config` the forward binds `0.0.0.0:11434`, so **both** layouts work;
the bridge layout additionally keeps agents on its own network with DNS.)

Caveats of the shared-netns layout:

- `network_mode` and `networks:` are mutually exclusive for a service
  (podman-compose 1.3.0 rejects a service containing both keys).
- The target container must be **running** at join time; `depends_on` gives
  startup ordering but not liveness — if the tunnel's `ssh` exits, the container
  dies and everything sharing its namespace dies with it.
- podman support: podman-compose implements this as `--net container:<id>`;
  some older podman-compose releases had bugs with it.

## The error: `container create failed (no logs from conmon)`

### Symptom

With `network_mode: "service:ollama"` (+ `depends_on`) enabled, creating the
`agents` container fails reproducibly (exit 126 via podman-compose):

```
Error: container create failed (no logs from conmon): conmon bytes "":
readObjectStart: expect { or n, but found ..., error found in #0 byte of ...
```

while the `ollama` tunnel container in the same run creates and starts fine.

### What "no logs from conmon" actually is

This message is a **wrapper error that hides the real cause**: conmon died
before emitting any event, so podman had nothing to report. The real error is
logged by conmon to the journal. `journalctl -t conmon` showed it:

```
conmon <id> <error>: Failed to receive console file descriptor Communication error on send
```

This is the signature of the **conmon#493** failure family — the console
(TTY) file-descriptor exchange between podman and conmon. It only affects
containers created with `--tty`, and `agents` is the only container in this
stack that gets `--tty` (the tunnel runs `-d`). That is precisely why the
tunnel container always creates fine while `agents` always fails, and why
conmon dies *silently* (it fails in the fd exchange before emitting events).

### Investigation timeline

1. **Container name collision (ruled out as the trigger).**
   `compose.yaml` and `compose-remote.yaml` originally shared project name
   `ai-tools` and service name `ollama`, producing the identical container name
   `ai-tools_ollama_1`. podman-compose 1.3.0 reacts to the collision badly
   (create fails with exit 125, then it silently `podman start`s the stale
   container anyway — see containers/podman-compose#811). Renaming the remote
   project to `ai-tools-remote` removed the collision — the error persisted
   unchanged, so the collision was real but not the cause.
2. **Scope narrowed from inside the running container.** The failing container
   is the only one with `--network=container:` + `--userns keep-id:uid=...,gid=...`
   + `--tty`; the tunnel container has none of these and always succeeds.
   Podman storage, conmon, cgroups and the bridge network are all healthy
   (verified from inside: agents reaches the remote Ollama 0.40.26 via the
   `ollama` DNS alias while the shared-netns layout is off).
3. **Version analysis.** Environment: podman 5.4.2, conmon 2.1.12, runc 1.5.3
   (no crun), rootless. The conmon#493 console-fd JSON parsing bug was fixed by
   conmon PR #593, which first shipped in **conmon 2.2.0** (latest 2.2.1,
   2026-02-12). **conmon 2.1.12 predates that fix.**
4. **The failures are intermittent.** The journal shows successful interactive
   creations (`stdio_input read failed` warnings — these only occur for
   containers that actually started with `-i`) interleaved with console-fd
   failures as close as 7 seconds apart (15:27:13 success → 15:27:20 failure).
   This matches the race-condition reports in the family (crun#1524,
   podman#27335). The "network_mode on → fails" correlation may therefore be
   partly coincidental: the flag changes shift timing rather than being the
   deterministic trigger.

### Related reports

- containers/conmon#493 — the original report; fixed by conmon PR #593 (v2.2.0).
- openSUSE Bug 1258477 — same error with rootless + `--userns=keep-id` + TTY +
  runc **on conmon 2.2.0 / podman 5.7.1**: the same configuration class as
  this setup, so upgrading conmon may not fully resolve it.
- containers/podman#22078 — `--userns=keep-id:uid=1001,gid=0` produced the
  identical "no logs from conmon" error.
- podman#22274, podman#27335, crun#1524 — further rootless/runc/TTY variants
  and races around this error message.

## Action plan

1. **Upgrade conmon to ≥ 2.2.0** (2.2.1), verify the conmon podman actually
   uses via `podman info` (not just `conmon --version` from PATH), and re-test
   the previously failing configuration several times.
2. **Install crun and test it as the runtime**
   (`podman --runtime /usr/bin/crun ...`, or `runtime = "crun"` under
   `[engine]` in `~/.config/containers/containers.conf`) — different runtime,
   different console/TTY code path.
3. **Bisect with repetition** (3–5 runs each) to separate deterministic
   triggers from races:
   - plain TTY: `podman run --rm -it debian:trixie true`
   - `+ --userns keep-id:uid=1001,gid=1001 -u 1001:1001`
   - `+ --network=container:ai-tools-remote_ollama_1`
4. **Try plain `userns_mode: "keep-id"`** (no `:uid=`/`:gid=` sub-options) in
   `compose-common.yaml` — the sub-option form appears in several of the
   reports above and is functionally redundant for one's own UID.
5. If it persists on conmon 2.2.x, openSUSE Bug 1258477 is the closest
   existing report; contribute data points there or file upstream.

## Current working configuration & practical notes

The bridge layout (`network_mode` commented out) works end-to-end today:
agents reaches the tunnel via the `ollama` DNS alias on the `egress` network.

- With the bridge layout, anything configuring the Ollama endpoint inside
  agents must use **`http://ollama:11434`**, not `127.0.0.1:11434`.
- The `SERVER_URL: http://127.0.0.1:11434` environment variable that existed
  in the committed version of `compose-remote.yaml` belonged to the
  shared-netns layout; if/when `network_mode` works reliably, `127.0.0.1`
  becomes correct again inside agents.
- Keep `depends_on` when re-enabling `network_mode` so the tunnel starts
  first — joining a netns requires the target container to be running.