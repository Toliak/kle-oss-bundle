# kle-oss-bundle

Concrete bundle for building the `pinp` package with `klepkg`. The bundle targets
Debian on `linux/amd64` and consumes package definitions from the external
`kle-oss-packages` repository.

## Prerequisites

Host:

- GNU Make;
- a POSIX shell;
- `curl`;
- `sha256sum`.

Running `make build` additionally requires:

- Podman;
- GNU tar with zstd support;
- `zstd`;
- `sha256sum`;
- coreutils.

The host does not need Git, a YAML runtime, or a preinstalled `klepkg`.
`klepkg` is a static binary downloaded by the root Makefile to `./klepkg`
(gitignored) and verified against a pinned SHA-256 in `bootstrap.mk` before its
first execution. All `klepkg` commands run directly on the host; only the
generated build Makefile invokes Podman.

## Workflow

1. `make init` downloads `klepkg-<version>-linux-<arch>` from the release URL,
   verifies it against the per-architecture SHA-256 in `bootstrap.mk`, and
   installs it as `./klepkg`. It then runs `./klepkg init`, which materializes
   the declared repositories under `.packages/` using pure-Go go-git and writes
   `repositories.lock`. Only `init` may use the network.
2. `make configure` runs `./klepkg configure` directly on the host; it collects
   the environment-value dialog and writes `.bundle/config.yaml` (and
   `.bundle/config.secrets` when secret values are provided). `make init` does
   not create configuration automatically.
3. `make verify` runs `./klepkg check` offline on the host with no Podman or
   network access.
4. `make generate` runs `./klepkg generate` offline and writes
   `generated/Makefile` atomically.
5. `make build PACKAGE=pinp [TARGET=debian]` invokes the generated Makefile,
   which uses Podman. When `TARGET` is omitted, the generated Makefile uses the
   explicit default target from `bundle.yaml`.

`make configure`, `make verify`, and `make generate` require an existing
`./klepkg` and never download it; run `make init` first. `make clean` removes
`build/`, `out/`, and `generated/`.

## Execution model

All `klepkg` commands run directly on the host; there is no bootstrap container
or runner script. `make init` is the only step that downloads the tool and uses
the network; `configure`, `verify`, and `generate` are offline and Podman-free.
`make build` delegates to `generated/Makefile`, which invokes Podman for each
build node.

A user who distrusts host execution can run the entire workflow inside their
own development container. Builds still require Podman, so that container must
provide it; nested Podman is not part of the default design.

## `bootstrap.mk` variables

Bootstrap pins live in `bootstrap.mk`, a Make-compatible include with `?=`
defaults:

- `KLEPKG_VERSION` — the requested release, default `v0.1.0`;
- `KLEPKG_BASE_URL` — the release URL, derived from the version by default;
- `KLEPKG_SHA256_AMD64` and `KLEPKG_SHA256_ARM64` — required artifact hashes.

There is no bootstrap image. Release assets are raw per-architecture static
binaries:

- `klepkg-$(KLEPKG_VERSION)-linux-amd64`;
- `klepkg-$(KLEPKG_VERSION)-linux-arm64`;
- `SHA256SUMS` (optional).

`make init` verifies the downloaded asset against `bootstrap.mk` instead of
trusting a checksum downloaded from the same location. Until the configured
release is published, initialization cannot complete. To test locally hosted
artifacts, serve them over HTTP and override the base URL and the relevant hash:

```sh
make init \
  KLEPKG_BASE_URL=http://127.0.0.1:8000 \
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

For non-interactive use, pass an answers file:

```sh
make configure CONFIGURE_ARGS="--answers answers.yaml"
```

The answers file must be a host path readable by the `klepkg` process.
`KLEPKG_<NAME>` (or the plain variable name) in the environment supplies a
value when the dialog would otherwise prompt.

## Updating repositories

Repository revisions are locked in `repositories.lock`. A successful
`make init` creates this file; commit it. Later runs honor the locked commit and
do not follow moved refs. Refresh the lock explicitly with:

```sh
make init UPDATE=1
```

## Recovery and cleanup

- Re-download the tool: remove `./klepkg` and run `make init` again.
- Re-clone repositories: remove `.packages/` and run `make init` again.
- Reset configuration answers: remove `.bundle/` and run `make configure`.
- Remove build outputs: `make clean`.
- After changing package definitions, rerun `make verify`, `make generate`, and
  the relevant `make build`.

The committed repository configuration does not include `repositories.lock`
until initialization has succeeded. `make verify` and `make generate` require
the lock and the materialized repository, so run `make init` first and commit the
resulting `repositories.lock`.
