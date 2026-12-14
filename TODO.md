# kle-oss-bundle TODO

Status: initial bundle wired to the implemented CLI. Release hosting for the pinned tool and a committed `repositories.lock` remain external prerequisites. See `../DETAILS.md` for the design baseline and canonical decisions/deferrals (§16), and `../AGENTS.md` for workspace rules.

Settled decisions:

- The tool is distributed as an **architecture-specific static binary** verified by SHA-256, downloaded inside a pinned bootstrap container. No OCI tool image.
- No git submodules. External package repositories are described in `repositories.yaml` and materialized under an ignored workspace directory.
- Host requirements: Make, Podman, a shell, and explicitly documented utilities. No host Git, curl, YAML runtime, or installed `klepkg`.
- User workflow: `make init`, `make configure`, `make verify`, `make generate`, `make build PACKAGE=<name> [TARGET=<name>]`.
- Environment-variable **definitions** live in `configure.yaml`, owned by this bundle; `klepkg configure` collects the values. Passing values to packages is deferred (`../DETAILS.md` §16, item 5).
- Host `make init` only starts the pinned bootstrap container; tool acquisition, configuration-on-demand, and repository/lock handling happen inside (§16, items 1-2).
- `make build` without `TARGET` uses the explicit default target from `bundle.yaml` (§16, item 9).

## Bootstrap contract

- [x] Pin a multi-arch bootstrap image by digest in the root `Makefile` (`BOOTSTRAP_IMAGE`). It provides shell, downloader, `sha256sum`, Git, CA certificates, tar/coreutils, and utilities needed to run the static tool binary and fetch repositories.
- [x] Map host architecture (`uname -m`) to `amd64` / `arm64` artifact names; reject unsupported architectures.
- [x] `make init`: start one bootstrap container with the bundle mounted read-write and `--userns=keep-id`.
- [x] Inside it, download `klepkg-<version>-linux-<arch>` and `SHA256SUMS` from the versioned release URL (`KLEPKG_BASE_URL` / `KLEPKG_VERSION`), verify the checksum **before executing anything**, and install the binary under `.tool/`. An existing executable is cached. The release assets must exist at the pinned URL.
- [x] Inside it, resolve `repositories.yaml`, materialize external repositories under `.packages/`, check out locked revisions, and write `repositories.lock` (performed by `klepkg init`).
- [x] `make configure`: offline container run of `.tool/klepkg configure`; reads `configure.yaml`, runs the kickstart-like dialog, and writes resolved values under `.bundle/`.
- [x] `make init` runs `configure --defaults` only when `.bundle/config.yaml` is missing, then downloads repositories so a configured secret (e.g. an optional GitHub token) is available in time; standalone `make configure` remains for reruns (§16, item 2).
- [x] Pass secret values to the initialization container only for the initialization duration via the environment; never persist them into generated build files.
- [x] Make `make init` idempotent; never overwrite bundle-local packages; never silently follow moved tags when a lock exists (lock handling is owned by `klepkg init`).
- [x] `make verify`: offline container run of `.tool/klepkg check`; mount sources read-only where possible; no writes.
- [x] `make generate`: offline container run of `.tool/klepkg generate`; writes `generated/Makefile` atomically; no Podman builds and no Make execution.
- [x] `make build PACKAGE=<name> [TARGET=<name>]`: host wrapper around `generated/Makefile`, which invokes Podman directly. No tool, Git, curl, or YAML parsing on the host.
- [x] Implement `TARGET` omission as the explicit default target from `bundle.yaml`; `TARGET=all` is deferred until needed (§16, item 9).
- [x] Document that tool acquisition happens only in `init`; `verify`, `generate`, and `build` must not download the tool.
- [x] Do not introduce Podman-in-Podman as the default design.

## Skeleton

- [x] `bundle.yaml` — selected packages, enabled targets, pinned tool version, and explicit default target.
- [x] `targets.yaml` — real targets with pinned `base_image` digests and `platform`; no placeholder digests.
- [x] `configure.yaml` — environment-variable definitions only: name, prompt, type, default, required, validation, scope. No secret values.
- [x] `repositories.yaml` — external `git` entries (plus local `path` entries when a bundle needs them).
- [x] `packages/` — bundle-local package definitions (none in this bundle).
- [x] Root `Makefile` — handwritten host entry point with `help` and argument validation; simplification is deferred below.
- [x] `generated/` — generated build files, created by `make generate`, not hand-edited.
- [x] `.gitignore` for `.tool/`, `.bundle/` (resolved config and secrets), `.packages/`, `build/`, `out/`, and generated files.
- [x] `README.md` — prerequisites, workflow, host/container boundary, configuration, and recovery instructions.

## Repositories and lock data

- [ ] Implement `repositories.lock` as versioned, deterministic YAML with name, source, requested ref, resolved commit, and schema version; exact field names are part of schema design (§16, item 6). The format exists in `klepkg`; the committed lock is produced by a successful `make init` once the tool release is available.
- [x] Default to locked revisions; explicit `klepkg init --update` / `make init UPDATE=1` refreshes; never silently follow moved tags (§16, item 6).
- [x] Validate paths so repositories and package names cannot escape `.packages/` or the build context (enforced by `klepkg`).
- [ ] Commit declarative configuration and lock data; ignore downloaded repositories and tools. Declarative configuration is committed now; `repositories.lock` must be committed after the first successful `make init`.
- [x] Keep resolved secrets in a restrictive-permission file (e.g. `.bundle/config.secrets`, mode 0600) or supply them at runtime; never in ARG values, generated Makefiles, manifests, or logs.
- [x] Document how to re-run `make configure` and how to supply non-interactive answers in CI.

## Integration

- [x] Configure at least one real target without placeholder image digests.
- [ ] Reference `kle-oss-packages` as an external repository pinned by lock data. The repository is referenced; lock pinning becomes effective after `make init`.
- [ ] Add the first real package only after the `klepkg` end-to-end fixture works.
- [ ] Acceptance: repeat `make init`, `make configure`, `make verify`, `make generate` without changes; then run `make build PACKAGE=... TARGET=...`.
- [ ] Acceptance: `make verify` fails on missing required configured values; secrets never appear in generated files, logs, or manifests.
- [ ] Acceptance: no-op rebuilds, dependent rebuilds after package changes, target-specific rebuilds, `make -j` parallelism, and failed-build cleanup.
- [ ] Acceptance: generated Makefile runs without `klepkg`; `verify` and `generate` work offline.
- [x] Document repository updates, cleanup, and recovery from failed initialization.

## Host/container boundary

| Step | Host | Container |
| --- | --- | --- |
| `init` | Make + Podman start pinned bootstrap | Download/verify/install tool, run `configure` if needed, `klepkg init` fetches repositories and writes lock |
| `configure` | Make + Podman start tool container | Collect and validate environment values, offline |
| `verify` | Make + Podman start tool container | Validate everything, offline |
| `generate` | Make + Podman start tool container | Resolve graph, write Makefile |
| `build` | Make runs generated Makefile, invokes Podman | Compile and package each build node |

The host runs no Git, curl, or YAML parsing; `make init` invokes `configure` on demand, and standalone `make configure` remains for reruns (§16, items 1-2).

## Deferred

- [ ] Simplify the root `Makefile`. It currently concentrates the public workflow, tool bootstrap/install, container invocation policy, configuration sequencing, and secret handling. Candidate direction: keep a thin public Makefile, move stable pins/container helpers into included Make fragments, and move tool acquisition/installation into a bundle-local helper executed inside the pinned bootstrap container. Do not change this until the design is discussed and accepted.

## Open decisions

None. The bootstrap image digest and tool release URL are pinned in the root `Makefile`; signatures and trust policy remain deferred (`../DETAILS.md` §13). Publishing the tool release and committing `repositories.lock` are external prerequisites.
