# kle-oss-bundle TODO

Status: skeleton only. See `../DETAILS.md` for the design baseline and canonical decisions/deferrals (§16), and `../AGENTS.md` for workspace rules.

Settled decisions:

- The tool is distributed as an **architecture-specific static-binary archive** verified by SHA-256, downloaded inside a pinned bootstrap container. No OCI tool image.
- No git submodules. External package repositories are described in `repositories.yaml` and materialized under an ignored workspace directory.
- Host requirements: Make, Podman, a shell, and explicitly documented utilities. No host Git, curl, YAML runtime, or installed `klepkg`.
- User workflow: `make init`, `make configure`, `make verify`, `make generate`, `make build PACKAGE=<name> [TARGET=<name>]`.
- Environment-variable **definitions** live in `configure.yaml`, owned by this bundle; `klepkg configure` collects the values. Passing values to packages is deferred (`../DETAILS.md` §16, item 5).
- Host `make init` only starts the pinned bootstrap container; tool acquisition, configuration-on-demand, and repository/lock handling happen inside (§16, items 1-2).
- `make build` without `TARGET` uses the explicit default target from `bundle.yaml` (§16, item 9).

## Bootstrap contract

- [ ] Pin a multi-arch bootstrap image by digest; exact identity is deferred to implementation (§16, item 3). It must contain shell, downloader, `sha256sum`, Git, CA certificates, tar/coreutils, and utilities needed to run the static tool binary and fetch repositories.
- [ ] Map host architecture (`uname -m`) to `amd64` / `arm64` artifact names.
- [ ] `make init`: start the bootstrap container with the bundle mounted read-write.
- [ ] Inside it, download `klepkg-<version>-linux-<arch>` and `SHA256SUMS` from the versioned release URL pinned by `bundle.yaml`, verify the checksum **before executing anything**, and install the binary under `.tool/`; exact URL/source waits for release hosting (§16, item 4).
- [ ] Inside it, resolve `repositories.yaml`, materialize external repositories under `.packages/`, check out locked revisions, and write `repositories.lock`.
- [ ] `make configure`: offline container run of `.tool/klepkg configure`; reads `configure.yaml`, runs the kickstart-like dialog, and writes resolved values under `.bundle/`.
- [ ] `make init` runs `configure` only when required values are missing, then downloads repositories so a configured secret (e.g. an optional GitHub token) is available in time; standalone `make configure` remains for reruns (§16, item 2).
- [ ] Pass secret values to the initialization container only for the duration of the download; never persist them into generated build files.
- [ ] Make `make init` idempotent; never overwrite bundle-local packages; never silently follow moved tags when a lock exists.
- [ ] `make verify`: offline container run of `.tool/klepkg check`; mount sources read-only where possible; no writes.
- [ ] `make generate`: offline container run of `.tool/klepkg generate`; writes `generated/Makefile` atomically; no Podman builds and no Make execution.
- [ ] `make build PACKAGE=<name> [TARGET=<name>]`: host wrapper around `generated/Makefile`, which invokes Podman directly. No tool, Git, curl, or YAML parsing on the host.
- [ ] Implement `TARGET` omission as the explicit default target from `bundle.yaml`; `TARGET=all` is deferred until needed (§16, item 9).
- [ ] Document that tool acquisition happens only in `init`; `verify`, `generate`, and `build` must not download the tool.
- [ ] Do not introduce Podman-in-Podman as the default design.

## Skeleton

- [ ] `bundle.yaml` — selected packages, enabled targets, pinned tool version, and explicit default target.
- [ ] `targets.yaml` — real targets with pinned `base_image` digests and `platform`; no placeholder digests.
- [ ] `configure.yaml` — environment-variable definitions only: name, prompt, type, default, required, validation, scope. No secret values.
- [ ] `repositories.yaml` — local `path` entry plus external `git` entries.
- [ ] `packages/` — bundle-local package definitions.
- [ ] Root `Makefile` — small, stable, handwritten host entry point with `help` and argument validation.
- [ ] `generated/` — generated build files, not hand-edited.
- [ ] `.gitignore` for `.tool/`, `.bundle/` (resolved config and secrets), `.packages/`, `build/`, `out/`, and generated files.
- [ ] `README.md` — prerequisites, workflow, host/container boundary, configuration, and recovery instructions.

## Repositories and lock data

- [ ] Implement `repositories.lock` as versioned, deterministic YAML with name, source, requested ref, resolved commit, and schema version; exact field names are part of schema design (§16, item 6).
- [ ] Default to locked revisions; explicit `klepkg init --update` / `make init UPDATE=1` refreshes; never silently follow moved tags (§16, item 6).
- [ ] Validate paths so repositories and package names cannot escape `.packages/` or the build context.
- [ ] Commit declarative configuration and lock data; ignore downloaded repositories and tools.
- [ ] Keep resolved secrets in a restrictive-permission file (e.g. `.bundle/config.secrets`, mode 0600) or supply them at runtime; never in ARG values, generated Makefiles, manifests, or logs.
- [ ] Document how to re-run `make configure` and how to supply non-interactive answers in CI.

## Integration

- [ ] Configure at least one real target without placeholder image digests.
- [ ] Reference `kle-oss-packages` as an external repository pinned by lock data.
- [ ] Add the first real package only after the `klepkg` end-to-end fixture works.
- [ ] Acceptance: repeat `make init`, `make configure`, `make verify`, `make generate` without changes; then run `make build PACKAGE=... TARGET=...`.
- [ ] Acceptance: `make verify` fails on missing required configured values; secrets never appear in generated files, logs, or manifests.
- [ ] Acceptance: no-op rebuilds, dependent rebuilds after package changes, target-specific rebuilds, `make -j` parallelism, and failed-build cleanup.
- [ ] Acceptance: generated Makefile runs without `klepkg`; `verify` and `generate` work offline.
- [ ] Document repository updates, cleanup, and recovery from failed initialization.

## Host/container boundary

| Step | Host | Container |
| --- | --- | --- |
| `init` | Make + Podman start pinned bootstrap | Download/verify/install tool, run `configure` if needed, `klepkg init` fetches repositories and writes lock |
| `configure` | Make + Podman start tool container | Collect and validate environment values, offline |
| `verify` | Make + Podman start tool container | Validate everything, offline |
| `generate` | Make + Podman start tool container | Resolve graph, write Makefile |
| `build` | Make runs generated Makefile, invokes Podman | Compile and package each build node |

The host runs no Git, curl, or YAML parsing; `make init` invokes `configure` on demand, and standalone `make configure` remains for reruns (§16, items 1-2).

## Open decisions

None. Exact bootstrap image identity and tool archive URL are deferred to implementation (§16, items 3-4); all other shared decisions and deferrals are recorded in `../DETAILS.md` §16.
