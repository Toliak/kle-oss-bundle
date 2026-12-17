# kle-oss-bundle TODO

Status: initial bundle complete. The committed `repositories.lock` pins `kle-oss-packages`, and the bundle acceptance workflow passes through its actual Make targets; the pinned tool release is not required for local testing because the wrapper pins can be overridden for a development build. See `../klepkg/docs/design.md` for the design baseline and canonical decisions/deferrals (§16), and `../AGENTS.md` for workspace rules.

Settled decisions:

- The tool is distributed as an **architecture-specific static binary** verified by SHA-256, lazily downloaded by `./klepkgw` to `.tool/klepkg` (gitignored). No bootstrap container, OCI tool image, or runtime archive; no root Makefile.
- The bundle contains a self-contained copy of `klepkgw` (canonical source at `klepkg/wrapper/klepkgw`) and public shell-compatible `klepkgw.conf` with environment-overridable version, release URL, and per-architecture hash pins. No `klepkg` command installs or updates the wrapper.
- No git submodules. External package repositories are described in the `repositories` section of `bundle.yaml` and materialized under an ignored workspace directory.
- Host requirements: a POSIX shell, coreutils, `sha256sum`, and `curl` or `wget` for tool acquisition. `./klepkgw bundle:build` additionally requires GNU Make, Podman, and coreutils; host archive tools are not required because packages create archives inside their Containerfile. No host Git, YAML runtime, or preinstalled `klepkg`.
- User workflow: `./klepkgw klepkg:init [--update]`, `./klepkgw klepkg:configure`, `./klepkgw klepkg:check`, `./klepkgw klepkg:generate`, `./klepkgw bundle:build [PACKAGE=<name>] [TARGET=<name>]`, `./klepkgw bundle:clean`.
- Variable **definitions** live in package `ARG.yaml` files (scoped as `<local-package>/<ARG>`); `bundle-config.yaml` stores committed non-secret values/wiring, and `klepkg configure` collects values. Resolved non-secret values are passed to packages as build ARGs (§16, item 5).
- `./klepkgw klepkg:init` installs/verifies the tool if needed, materializes repositories, and writes the lock. Configuration is always an explicit `./klepkgw klepkg:configure`.
- The wrapper invokes `klepkg` directly on the host; there is no `scripts/` directory or runner policy. `klepkg init` uses pure-Go go-git v6 (no Git CLI), supporting SHA-1 and SHA-256 repositories. Any `klepkg:*` command may acquire the tool lazily; once installed, `check` and `generate` run offline and Podman-free. `bundle:*` commands never download the tool. A user who distrusts host execution can run the entire workflow inside their own container; builds still require Podman.
- `./klepkgw bundle:build` without `TARGET` uses the explicit default target from `bundle.yaml` (§16, item 9).

## Bootstrap contract

- [x] Provide public `klepkgw.conf` as a shell-compatible file with environment-overridable defaults: `KLEPKG_VERSION`, `KLEPKG_BASE_URL`, `KLEPKG_SHA256_AMD64`, `KLEPKG_SHA256_ARM64`. No `BOOTSTRAP_IMAGE` and no runtime archive.
- [x] Map host architecture (`uname -m`) to `amd64` / `arm64` artifact names; reject unsupported architectures.
- [x] `./klepkgw klepkg:*` lazily downloads `klepkg-<version>-linux-<arch>` from the versioned release URL and verifies it against the expected hash in `klepkgw.conf` **before executing anything**, then installs it as `.tool/klepkg` (gitignored). An existing executable with a matching hash is cached without network access. A `KLEPKG_FILE` path supplied through the environment is copied and atomically replaces `.tool/klepkg` on every invocation without checksum verification for local development; a `KLEPKG_FILE` set only in `klepkgw.conf` is ignored. Prefer `curl` and fall back to `wget`; release assets are raw per-architecture binaries (optional `SHA256SUMS`).
- [x] `./klepkgw klepkg:init` runs `klepkg init`, which resolves the `repositories` section of `bundle.yaml`, materializes external repositories under `.packages/` using pure-Go go-git v6 (no Git CLI), checks out locked revisions, and writes `repositories.lock`.
- [x] `./klepkgw klepkg:configure`: direct host run of `klepkg configure`; reads package `ARG.yaml` definitions, runs the kickstart-like dialog, and writes non-secret overrides to `bundle-config.yaml` plus secrets under `.bundle/`.
- [x] `./klepkgw klepkg:init` does not create or update configuration; `./klepkgw klepkg:configure` is an explicit workflow step.
- [x] Keep initialization free of configured secrets; `./klepkgw klepkg:init` passes no configured secret values.
- [x] Make initialization idempotent; never overwrite bundle-local packages; never silently follow moved tags when a lock exists (lock handling is owned by `klepkg init`).
- [x] `./klepkgw klepkg:check`: direct host run of `klepkg check`; once the tool is installed, no writes, no Podman, no validation-time network access, and no downloads.
- [x] `./klepkgw klepkg:generate`: direct host run of `klepkg generate`; writes `generated/Makefile` and `generated/klepkg-build.sh` atomically; no Podman builds and no Make execution.
- [x] `./klepkgw bundle:build [PACKAGE=<name>] [TARGET=<name>]`: host wrapper around `generated/Makefile` and its generated shell helper, which invoke local Podman directly. Omitting `PACKAGE` builds all compatible packages for `TARGET`; `TARGET=all` builds all target branches. No tool, Git, or YAML parsing on the host.
- [x] Implement `TARGET` omission as the explicit default target from `bundle.yaml`; `PACKAGE` omission builds all compatible packages for the target, and `TARGET=all` builds all target branches (§16, item 9).
- [x] Document that `klepkg:*` tool acquisition is lazy and may download `.tool/klepkg`; `bundle:*` commands never download it.
- [x] Do not introduce Podman-in-Podman as the default design; isolation is the user's own container, and builds still require Podman.
- [x] Document testing with a development build: environment-supplied `KLEPKG_FILE` re-copies the binary on every invocation without checksum verification, local HTTP servers use matching `KLEPKG_SHA256_*` overrides, and local `file://` repository URLs support offline `init`.

## Skeleton

- [x] `bundle.yaml` — single declarative bundle configuration: selected packages nested under repositories (with optional local names, dependency rename rules, and environment allowlists), reusable `build_environments` (per-platform pinned `base_image` or package-built base with `source_environment`, `family`, no placeholders), explicit default artifact target, `repositories`, and `bundle-config.yaml` for non-secret values and wiring (variable definitions live in package `ARG.yaml`).
- [x] `packages/` — bundle-local package definitions (none in this bundle).
- [x] `klepkgw` — checked-in executable copy of the canonical `klepkg/wrapper/klepkgw`; dispatches `klepkg:*` and `bundle:*` commands.
- [x] `klepkgw.conf` — public shell-compatible environment-overridable defaults for tool version, release URL, and per-architecture hashes; no bootstrap image.
- [x] `generated/` — generated build files, created by `./klepkgw klepkg:generate`, not hand-edited.
- [x] `.gitignore` for `.tool/` (downloaded tool), `.bundle/config.secrets` and temp files, `.packages/`, `build/`, `out/`, and generated files; `bundle-config.yaml` is committed.
- [x] `README.md` — concise bundle-specific purpose, targets/environments, quick start, and links to shared `klepkg/docs/`; generic workflow, configuration, wrapper, and recovery documentation lives in `klepkg`.

## Repositories and lock data

- [x] Implement `repositories.lock` as versioned, deterministic YAML with name, source, requested ref, resolved commit, and schema version; exact field names are part of schema design (§16, item 6). The committed lock is produced by a successful `./klepkgw klepkg:init` (a development build can be used via the environment overrides documented in `../klepkg/docs/wrapper.md`).
- [x] Default to locked revisions; explicit `./klepkgw klepkg:init --update` refreshes; never silently follow moved tags (§16, item 6).
- [x] Validate paths so repositories and package names cannot escape `.packages/` or the build context (enforced by `klepkg`).
- [x] Commit declarative configuration and lock data; ignore downloaded repositories and tools.
- [x] Keep resolved secrets in a restrictive-permission file (e.g. `.bundle/config.secrets`, mode 0600) or supply them at runtime; never in ARG values, generated Makefiles, manifests, or logs.
- [x] Document how to re-run `./klepkgw klepkg:configure` and how to supply non-interactive answers in CI.

## Integration

- [x] Configure Debian amd64/arm64 build environments with pinned per-architecture image digests; derive `linux/amd64` and `linux/arm64` artifact targets from explicit package selectors.
- [x] Reference `kle-oss-packages` as an external repository pinned by lock data.
- [x] Add the first real package only after the `klepkg` end-to-end fixture works.
- [x] Acceptance: repeat `./klepkgw klepkg:init`, `./klepkgw klepkg:configure`, `./klepkgw klepkg:check`, `./klepkgw klepkg:generate` without changes; then run `./klepkgw bundle:build PACKAGE=ls-go TARGET=linux/amd64` and `TARGET=linux/arm64`; also build `PACKAGE=pinp` for both targets on an amd64 host.
- [x] Acceptance: `./klepkgw klepkg:check` fails on missing required configured values; secrets never appear in generated files, logs, or manifests (covered by `klepkg` unit tests).
- [x] Acceptance: no-op rebuilds, dependent rebuilds after package changes, target-specific rebuilds, `make -j` parallelism, and failed-build cleanup (bundle no-op/failure cleanup plus `klepkg` end-to-end fixture).
- [x] Acceptance: generated Makefile runs without `klepkg`; `configure`, `check`, and `generate` run `klepkg` directly on the host, offline once the tool is installed, with no downloads and no Podman.
- [x] Document repository updates, cleanup, and recovery from failed initialization.
- [x] Keep wrapper integration tests in `klepkg` (`test/e2e/test_klepkgw.py`), not in the bundle; the bundle carries only the checked-in wrapper copy and wrapper configuration.

## Execution model

| Step | Host |
| --- | --- |
| `klepkg:init` | `./klepkgw` lazily downloads/verifies `.tool/klepkg`, then runs `klepkg init` (go-git materialization, lock) |
| `klepkg:configure` | `./klepkgw` runs `klepkg configure` directly, offline |
| `klepkg:check` | `./klepkgw` lazily ensures `.tool/klepkg`, then runs `klepkg check` directly, offline |
| `klepkg:generate` | `./klepkgw` lazily ensures `.tool/klepkg`, then runs `klepkg generate` directly, offline |
| `bundle:build` | `./klepkgw` runs `generated/Makefile` and its generated helper, which invoke local Podman |
| `bundle:clean` | `./klepkgw` removes `build/`, `out/`, and `generated/` |

All `klepkg` commands run directly on the host; there is no bootstrap container, runner script, or default container execution. The host needs no Git or YAML runtime. A user who distrusts host execution can run the entire workflow inside their own development container; builds still require Podman, so nested Podman is not part of the default design.

## Deferred

None.

## Open decisions

None. The tool version, release URL, and per-architecture hash pins live in `klepkgw.conf`; the canonical wrapper source lives in `klepkg/wrapper/klepkgw`; signatures and trust policy remain deferred (`../klepkg/docs/design.md` §13). Publishing the tool release is not required for integration testing because `klepkgw.conf` pins can be overridden for a development build (`../klepkg/docs/wrapper.md`).
