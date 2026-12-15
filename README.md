# kle-oss-bundle

Concrete bundle for building the `pinp` package with `klepkg`. The bundle targets
Debian on `linux/amd64` and consumes package definitions from the external
`kle-oss-packages` repository.

## Prerequisites

Host:

- a POSIX shell;
- coreutils;
- `sha256sum`;
- `curl` or `wget` for tool acquisition.

Running `./klepkgw bundle:build` additionally requires:

- GNU Make;
- Podman;
- GNU tar with zstd support;
- `zstd`;
- coreutils.

The host does not need Git, a YAML runtime, or a preinstalled `klepkg`.
`./klepkgw` is the checked-in bundle entry point; its canonical source lives in
the `klepkg` repository under `wrapper/klepkgw`. The wrapper lazily downloads the
static tool to `.tool/klepkg` (gitignored) and verifies it against a pinned
SHA-256 in `klepkgw.conf` before execution. All `klepkg` commands run directly
on the host; only the generated build Makefile invokes Podman.

## Workflow

1. `./klepkgw klepkg:init` lazily acquires `.tool/klepkg` if needed and runs
   `klepkg init`, which materializes the declared repositories under `.packages/`
   using pure-Go go-git and writes `repositories.lock`.
2. `./klepkgw klepkg:configure` runs `klepkg configure` directly on the host; it
   collects the environment-value dialog and writes `.bundle/config.yaml` (and
   `.bundle/config.secrets` when secret values are provided). Initialization
   does not create configuration automatically.
3. `./klepkgw klepkg:check` validates the bundle offline on the host with no
   Podman, writes, or validation-time network access.
4. `./klepkgw klepkg:generate` validates and writes `generated/Makefile`
   atomically.
5. `./klepkgw bundle:build PACKAGE=pinp [TARGET=debian]` invokes the generated
   Makefile, which uses Podman. When `TARGET` is omitted, the generated Makefile
   uses the explicit default target from `bundle.yaml`.
6. `./klepkgw bundle:clean` removes `build/`, `out/`, and `generated/`.

Any `klepkg:*` command may download the tool when `.tool/klepkg` is missing or
does not match `klepkgw.conf`. Once the tool is installed and verified, later
`klepkg:*` commands reuse it without network access. `bundle:*` commands never
download or require `klepkg`.

## Execution model

All `klepkg` commands run directly on the host; there is no bootstrap container,
runner script, or root Makefile. `./klepkgw` is a thin POSIX-shell entry point
that dispatches `klepkg:*` generic pass-through commands or `bundle:*` actions.
Tool acquisition and `klepkg init` repository materialization may use network
access; the Go `check`, `generate`, and `configure` commands themselves are
offline and Podman-free. `bundle:build` delegates to `generated/Makefile`, which
invokes Podman for each build node.

A user who distrusts host execution can run the entire workflow inside their
own development container. Builds still require Podman, so that container must
provide it; nested Podman is not part of the default design.

## `klepkgw.conf` variables

Tool pins live in `klepkgw.conf`, a public shell-compatible wrapper
configuration file with environment-overridable defaults:

- `KLEPKG_VERSION` — the requested release, default `v0.1.0`;
- `KLEPKG_BASE_URL` — the release URL, derived from the version by default;
- `KLEPKG_SHA256_AMD64` and `KLEPKG_SHA256_ARM64` — required artifact hashes.

There is no bootstrap image. Release assets are raw per-architecture static
binaries:

- `klepkg-$(KLEPKG_VERSION)-linux-amd64`;
- `klepkg-$(KLEPKG_VERSION)-linux-arm64`;
- `SHA256SUMS` (optional).

`./klepkgw` verifies the downloaded asset against `klepkgw.conf` instead of
trusting a checksum downloaded from the same location. Until the configured
release is published, initialization cannot complete. To test locally hosted
artifacts, serve them over HTTP and override the base URL and the relevant hash
as environment variables:

```sh
KLEPKG_BASE_URL=http://127.0.0.1:8000 \
KLEPKG_SHA256_AMD64=<sha256> \
  ./klepkgw klepkg:init
```

Keep the directory layout identical: the binary asset name is looked up directly
beneath the base URL.

## Configuration and secrets

`configure.yaml` contains environment-variable definitions only; no secret
value belongs in committed files. Non-secret answers are written to
`.bundle/config.yaml`. Secret answers are written to `.bundle/config.secrets`
with mode `0600`. Both paths are ignored by Git. Secrets are never written into
generated Makefiles, build manifests, or logs.

Configuration values are collected only by `./klepkgw klepkg:configure`;
`./klepkgw klepkg:init` does not consume them.

For non-interactive use, pass an answers file:

```sh
./klepkgw klepkg:configure --answers answers.yaml
```

The answers file must be a host path readable by the `klepkg` process.
`KLEPKG_<NAME>` (or the plain variable name) in the environment supplies a
value when the dialog would otherwise prompt.

## Updating repositories

Repository revisions are locked in `repositories.lock`. A successful
`./klepkgw klepkg:init` creates this file; commit it. Later runs honor the locked
commit and do not follow moved refs. Refresh the lock explicitly with:

```sh
./klepkgw klepkg:init --update
```

## Recovery and cleanup

- Re-download the tool: remove `.tool/klepkg` and run any `./klepkgw klepkg:*`
  command, such as `./klepkgw klepkg:init`.
- Re-clone repositories: remove `.packages/` and run `./klepkgw klepkg:init`.
- Reset configuration answers: remove `.bundle/` and run
  `./klepkgw klepkg:configure`.
- Remove build outputs: `./klepkgw bundle:clean`.
- After changing package definitions, rerun `./klepkgw klepkg:check`,
  `./klepkgw klepkg:generate`, and the relevant `./klepkgw bundle:build`.

The committed repository configuration does not include `repositories.lock`
until initialization has succeeded. `./klepkgw klepkg:check` and
`./klepkgw klepkg:generate` require the lock and the materialized repository, so
run `./klepkgw klepkg:init` first and commit the resulting `repositories.lock`.
