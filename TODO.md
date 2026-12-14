# kle-oss-bundle TODO

Status: initial bundle wired to the implemented CLI. Release hosting for the pinned tool and a committed `repositories.lock` remain external prerequisites. See `../DETAILS.md` for the design baseline and canonical decisions/deferrals (§16), and `../AGENTS.md` for workspace rules.

Settled decisions:

- The tool is distributed as an **architecture-specific static binary** verified by SHA-256, downloaded by the root Makefile to `./klepkg` (gitignored). No bootstrap container, OCI tool image, or runtime archive.
- Tool version, release URL, and per-architecture hashes are `?=` defaults in `bootstrap.mk`, a Make-compatible include; there is no bootstrap image and no `bootstrap.env`.
- No git submodules. External package repositories are described in `repositories.yaml` and materialized under an ignored workspace directory.
- Host requirements: GNU Make, a POSIX shell, `curl`, `sha256sum`. `make build` additionally requires Podman, GNU tar with zstd support, `zstd`, `sha256sum`, and coreutils. No host Git, YAML runtime, or preinstalled `klepkg`.
- User workflow: `make init`, `make configure`, `make verify`, `make generate`, `make build PACKAGE=<name> [TARGET=<name>]`.
- Environment-variable **definitions** live in `configure.yaml`, owned by this bundle; `klepkg configure` collects the values. Passing values to packages is deferred (`../DETAILS.md` §16, item 5).
- `make init` only installs and verifies the tool, materializes repositories, and writes the lock. Configuration is always an explicit `make configure`.
- The root Makefile installs/verifies `./klepkg` and invokes it directly on the host; there is no `scripts/` directory or runner policy. `klepkg init` uses pure-Go go-git (no Git CLI). Only `init` may use the network; `configure`, `verify`, and `generate` are offline and Podman-free. A user who distrusts host execution can run the entire workflow inside their own container; builds still require Podman.
- `make build` without `TARGET` uses the explicit default target from `bundle.yaml` (§16, item 9).

## Bootstrap contract

- [x] Provide `bootstrap.mk` as a Make-compatible include with `?=` defaults: `KLEPKG_VERSION`, `KLEPKG_BASE_URL`, `KLEPKG_SHA256_AMD64`, `KLEPKG_SHA256_ARM64`. No `BOOTSTRAP_IMAGE`, no `bootstrap.env`.
- [x] Map host architecture (`uname -m`) to `amd64` / `arm64` artifact names; reject unsupported architectures.
- [x] `make init` downloads `klepkg-<version>-linux-<arch>` from the versioned release URL and verifies it against the expected hash in `bootstrap.mk` **before executing anything**, then installs it as `./klepkg` (gitignored). An existing executable is cached. Only `init` may use the network; release assets are raw per-architecture binaries (optional `SHA256SUMS`).
- [x] `./klepkg init` resolves `repositories.yaml`, materializes external repositories under `.packages/` using pure-Go go-git (no Git CLI), checks out locked revisions, and writes `repositories.lock`.
- [x] `make configure`: direct host run of `./klepkg configure`; reads `configure.yaml`, runs the kickstart-like dialog, and writes resolved values under `.bundle/`.
- [x] `make init` does not create or update configuration; `make configure` is an explicit workflow step.
- [x] Keep initialization free of configured secrets; `make init` passes no configured secret values.
- [x] Make `make init` idempotent; never overwrite bundle-local packages; never silently follow moved tags when a lock exists (lock handling is owned by `klepkg init`).
- [x] `make verify`: direct host, offline run of `./klepkg check`; no writes, no Podman, no network, no downloads.
- [x] `make generate`: direct host, offline run of `./klepkg generate`; writes `generated/Makefile` atomically; no Podman builds and no Make execution.
- [x] `make build PACKAGE=<name> [TARGET=<name>]`: host wrapper around `generated/Makefile`, which invokes Podman directly. No tool, Git, or YAML parsing on the host.
- [x] Implement `TARGET` omission as the explicit default target from `bundle.yaml`; `TARGET=all` is deferred until needed (§16, item 9).
- [x] Document that tool acquisition happens only in `init`; `configure`, `verify`, `generate`, and `build` require an existing `./klepkg` and never download it.
- [x] Do not introduce Podman-in-Podman as the default design; isolation is the user's own container, and builds still require Podman.

## Skeleton

- [x] `bundle.yaml` — selected packages, enabled targets, and explicit default target.
- [x] `targets.yaml` — real targets with pinned `base_image` digests and `platform`; no placeholder digests.
- [x] `configure.yaml` — environment-variable definitions only: name, prompt, type, default, required, validation, scope. No secret values.
- [x] `repositories.yaml` — external `git` entries (plus local `path` entries when a bundle needs them).
- [x] `packages/` — bundle-local package definitions (none in this bundle).
- [x] Root `Makefile` — host workflow with `help` and argument validation; downloads/verifies `./klepkg` from `bootstrap.mk` pins and invokes it directly on the host.
- [x] `bootstrap.mk` — `?=` defaults for tool version, release URL, and per-architecture hashes; no bootstrap image.
- [x] `generated/` — generated build files, created by `make generate`, not hand-edited.
- [x] `.gitignore` for `./klepkg`, `.bundle/` (resolved config and secrets), `.packages/`, `build/`, `out/`, and generated files.
- [x] `README.md` — prerequisites, workflow, execution model, configuration, and recovery instructions.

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
- [ ] Acceptance: generated Makefile runs without `klepkg`; `configure`, `verify`, and `generate` run `./klepkg` directly on the host, offline, with no downloads and no Podman.
- [x] Document repository updates, cleanup, and recovery from failed initialization.

## Execution model

| Step | Host |
| --- | --- |
| `init` | Make downloads/verifies `./klepkg`, then runs `./klepkg init` (go-git materialization, lock) |
| `configure` | Make runs `./klepkg configure` directly, offline |
| `verify` | Make runs `./klepkg check` directly, offline |
| `generate` | Make runs `./klepkg generate` directly, offline |
| `build` | Make runs `generated/Makefile`, which invokes Podman |

All `klepkg` commands run directly on the host; there is no bootstrap container, runner script, or default container execution. The host needs no Git or YAML runtime. A user who distrusts host execution can run the entire workflow inside their own development container; builds still require Podman, so nested Podman is not part of the default design.

## Deferred

None.

## Open decisions

None. The tool version, release URL, and per-architecture hash pins live in `bootstrap.mk`; signatures and trust policy remain deferred (`../DETAILS.md` §13). Publishing the tool release and committing `repositories.lock` are external prerequisites.
