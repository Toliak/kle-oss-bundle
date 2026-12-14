# kle-oss-bundle

Concrete bundle for building the `pinp` package with `klepkg`. The bundle targets
Debian on `linux/amd64` and consumes package definitions from the external
`kle-oss-packages` repository.

## Prerequisites

Host:

- GNU Make;
- Podman;
- a POSIX shell.

Running `make build` on the generated Makefile additionally requires:

- GNU tar with zstd support;
- `zstd`;
- `sha256sum`.

The host does not need Git, curl, a YAML runtime, or an installed `klepkg`.
Initialization, configuration, verification, and generation run inside the
pinned bootstrap container. Only the generated build Makefile runs on the host,
and it invokes Podman directly.

When `KLEPKG_RUNNER=direct` is set, `klepkg` runs in the current environment
instead. Direct mode requires an executable `.tool/klepkg` for `configure`,
`verify`, and `generate`. `make init` in direct mode additionally requires
`curl`, `sha256sum`, and Git. Podman is not used in direct mode.

## Workflow

1. `make init` starts one bootstrap container with the bundle mounted
   read-write. Inside it, `klepkg-<version>-linux-<arch>` is downloaded from the
   release URL, verified against the per-architecture SHA-256 in
   `bootstrap.env`, and installed under `.tool/`. `klepkg init` then materializes
   the declared repositories under `.packages/` and writes
   `repositories.lock`.
2. `make configure` collects the environment-value dialog and writes
   `.bundle/config.yaml` (and `.bundle/config.secrets` when secret values are
   provided). `make init` does not create configuration automatically.
3. `make verify` runs `klepkg check` offline in the bootstrap container with the
   bundle mounted read-only.
4. `make generate` runs `klepkg generate` offline and writes
   `generated/Makefile` atomically.
5. `make build PACKAGE=pinp [TARGET=debian]` invokes the generated Makefile.
   When `TARGET` is omitted, the generated Makefile uses the explicit default
   target from `bundle.yaml`.

`make clean` removes `build/`, `out/`, and `generated/`.

## Host and container boundary

| Step | Host | Container |
| --- | --- | --- |
| `init` | Make calls `scripts/klepkg`, which starts the bootstrap container | Install and verify `klepkg`, materialize repositories, write lock |
| `configure` | Make calls `scripts/klepkg` | Collect and validate environment values, offline |
| `verify` | Make calls `scripts/klepkg` | Validate everything, offline |
| `generate` | Make calls `scripts/klepkg` | Resolve the graph, write `generated/Makefile`, offline |
| `build` | Make runs `generated/Makefile`, which invokes Podman | Build and package each node |

Container invocation policy lives in `scripts/klepkg`; the root Makefile only
expresses the workflow.

To use an environment that already has the required tools and no usable Podman,
select direct execution:

```sh
make init KLEPKG_RUNNER=direct
make verify KLEPKG_RUNNER=direct
make generate KLEPKG_RUNNER=direct
```

Direct mode applies to `klepkg` operations. Generated package builds still
require Podman.

## Tool release URL

Bootstrap pins live in `bootstrap.env`:

- `BOOTSTRAP_IMAGE` — the digest-pinned container image;
- `KLEPKG_VERSION` — the requested release, default `v0.1.0`;
- `KLEPKG_BASE_URL` — the release URL, derived from the version by default;
- `KLEPKG_SHA256_AMD64` and `KLEPKG_SHA256_ARM64` — required artifact hashes.

The release must provide:

- `klepkg-$(KLEPKG_VERSION)-linux-amd64`;
- `klepkg-$(KLEPKG_VERSION)-linux-arm64`;
- `SHA256SUMS`.

`make init` verifies the downloaded asset against `bootstrap.env` instead of
trusting a checksum downloaded from the same location. Until the configured
release is published, initialization cannot complete. To test locally hosted
artifacts, serve them over HTTP and override the base URL and the relevant hash:

```sh
make init \
  KLEPKG_BASE_URL=http://host.containers.internal:8000 \
  KLEPKG_SHA256_AMD64=<sha256>
```

Keep the directory layout identical: the binary asset name is looked up directly
beneath the base URL.

## Configuration and secrets

`configure.yaml` contains environment-variable definitions only; no secret
value belongs in committed files. Non-secret answers are written to
`.bundle/config.yaml`. Secret answers are written to `.bundle/config.secrets`
with mode `0600`. Both paths are ignored by Git. Secrets are never written into
generated Makefiles, build manifests, or logs.

Configuration values are collected only by `make configure`; `make init` does
not consume them.

For non-interactive use, pass an answers file through the container:

```sh
make configure CONFIGURE_ARGS="--answers answers.yaml"
```

The answers file must be inside the bundle directory so the container can read
it. `KLEPKG_<NAME>` (or the plain variable name) in the environment supplies a
value when the dialog would otherwise prompt.

## Updating repositories

Repository revisions are locked in `repositories.lock`. A successful
`make init` creates this file; commit it. Later runs honor the locked commit and
do not follow moved refs. Refresh the lock explicitly with:

```sh
make init UPDATE=1
```

## Recovery and cleanup

- Re-download the tool: remove `.tool/` and run `make init` again.
- Re-clone repositories: remove `.packages/` and run `make init` again.
- Reset configuration answers: remove `.bundle/` and run `make configure`.
- Remove build outputs: `make clean`.
- After changing package definitions, rerun `make verify`, `make generate`, and
  the relevant `make build`.

The committed repository configuration does not include `repositories.lock`
until initialization has succeeded. `make verify` and `make generate` require
the lock and the materialized repository, so run `make init` first and commit the
resulting `repositories.lock`.
