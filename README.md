# kle-oss-bundle

Concrete bundle for building the `ls-go` and `pinp` packages with `klepkg`. It
defines Debian amd64/arm64 build environments and consumes package definitions
from the external `kle-oss-packages` repository.

## Prerequisites

Host:

- a POSIX shell;
- coreutils;
- `sha256sum`;
- `curl` or `wget` for tool acquisition.

Running `./klepkgw bundle:build` additionally requires:

- GNU Make;
- local Podman with `--build-context` and `--output`;
- coreutils (including `sha256sum`).

No host archive tools are required; packages that need archives create them
inside their Containerfile.

The host does not need Git, a YAML runtime, or a preinstalled `klepkg`.
`./klepkgw` is the checked-in bundle entry point; its canonical source lives in
the `klepkg` repository under `wrapper/klepkgw`. The wrapper lazily downloads the
static tool to `.tool/klepkg` (gitignored) and verifies it against a pinned
SHA-256 in `klepkgw.conf` before execution. All `klepkg` commands run directly
on the host; only the generated build Makefile invokes Podman.

## Workflow

1. `./klepkgw klepkg:init` lazily acquires `.tool/klepkg` if needed and runs
   `klepkg init`, which materializes the declared repositories under `.packages/`
   using pure-Go go-git v6 (SHA-1 and SHA-256 repositories) and writes
   `repositories.lock`.
2. `./klepkgw klepkg:configure` runs `klepkg configure` directly on the host; it
   reads package `ARG.yaml` definitions, updates non-secret values in
   `bundle-config.yaml`, and writes `.bundle/config.secrets` when secret values
   are provided. Initialization does not create configuration automatically.
3. `./klepkgw klepkg:check` validates the bundle offline on the host with no
   Podman, writes, or validation-time network access.
4. `./klepkgw klepkg:generate` validates and writes `generated/Makefile`
   and `generated/klepkg-build.sh` atomically.
5. `./klepkgw bundle:build [PACKAGE=<name>] [TARGET=<artifact-platform>] [BUILD_ENVIRONMENT=<name>]`
   invokes the generated Makefile and its generated helper, which use local
   Podman. `TARGET` defaults to the explicit default artifact platform from
   `bundle.yaml` (for example `linux/amd64`); `TARGET=all` builds all derived
   artifact platforms. Each package/target selects the unique allowed
   host-native build environment from its repository/package allowlist;
   `BUILD_ENVIRONMENT=debian-amd64` / `debian-arm64` explicitly overrides it
   when allowed. Mixed environments can build in one invocation.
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
offline and Podman-free. `bundle:build` delegates to `generated/Makefile` and its
generated `klepkg-build.sh` helper, which invoke local Podman for each build
node.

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
trusting a checksum downloaded from the same location.

## Testing a development build

Until the configured release is published, the default pinned workflow cannot
complete. Build a static binary in a `klepkg` checkout, naming the asset after
`$KLEPKG_VERSION` and the host architecture (amd64 example):

```sh
make -C ../klepkg build VERSION=test1
cp ../klepkg/dist/klepkg ../klepkg/dist/klepkg-test1-linux-amd64
```

Point `KLEPKG_BASE_URL` at that directory with a `file://` URL supplied through
the environment:

```sh
KLEPKG_VERSION=test1 \
KLEPKG_BASE_URL=file://$PWD/../klepkg/dist \
  ./klepkgw klepkg:init --update
```

Environment-supplied `file://` base URLs are trusted local development sources:
the wrapper re-copies the asset into `.tool/klepkg` on every invocation and does
not check `KLEPKG_SHA256_*`, so rebuilding and rerunning is enough without
updating hashes. A `file://` URL committed in `klepkgw.conf` is not granted this
exception and still requires a matching checksum; never commit a local `file://`
URL. `file://` requires `curl`; `wget` does not support the `file` scheme, so a
wget-only host fails with a clear diagnostic before attempting a download.

Alternatively, serve the directory over HTTP and use the pinned workflow with
overrides (`http://` always verifies SHA-256):

```sh
KLEPKG_BASE_URL=http://127.0.0.1:8000 \
KLEPKG_SHA256_AMD64=<sha256> \
  ./klepkgw klepkg:init --update
```

Keep the directory layout identical: the binary asset name is looked up directly
beneath the base URL. `klepkg:init` without `--update` honors the commits already
recorded in `repositories.lock`; pass `--update` when you want to follow the
configured repository refs.

`bundle.yaml` is not environment-overridable. For a fully offline
development run of `./klepkgw klepkg:init`, point the `repositories` section at a local
git checkout with a `file://` URL (for example
`url: file:///absolute/path/to/kle-oss-packages`); go-git serves `file://`
repositories without a Git CLI. Keep such local-only changes out of commits.

## Configuration and secrets

`bundle.yaml` declares the bundle structure in a single file: selected packages
nested under `repositories` (with optional local names and dependency rename
rules and optional allowlisted build environments), reusable
`build_environments` (`build_platform`, `family`, and either a pinned base image
or a package-built base image referencing its sole image output and
`source_environment`), and `default_target`. Targets are artifact platforms
derived from package `containerfiles` selectors, one target per artifact
platform.
Variable definitions live in each selected package's `ARG.yaml` and are scoped
as `<local-package>/<ARG>`. No secret value belongs in committed files.

Non-secret values, overrides, and `${...}` wiring live in the committed
`bundle-config.yaml` at the bundle root; keys like `pinp/PINP_VERSION` override
package defaults, while unqualified keys are bundle-local values. `klepkg
configure` rewrites this file deterministically and does not preserve comments
or hand-authored formatting. Secret answers are written to the ignored
`.bundle/config.secrets` with mode `0600`. Secrets are never written into
generated Makefiles, build manifests, or logs.

Configuration values are collected only by `./klepkgw klepkg:configure`;
`./klepkgw klepkg:init` does not consume them.

For non-interactive use, pass an answers file:

```sh
./klepkgw klepkg:configure --answers answers.yaml
```

The answers file must be a host path readable by the `klepkg` process and uses
scoped keys such as `pinp/PINP_VERSION`. `KLEPKG_<LOCAL>__<ARG>` (for example
`KLEPKG_PINP__PINP_VERSION`), or `KLEPKG_<ARG>`, in the environment supplies a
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
- Reset configuration answers: edit or remove `bundle-config.yaml` and `.bundle/config.secrets`, then run
  `./klepkgw klepkg:configure`.
- Remove build outputs: `./klepkgw bundle:clean`.
- After changing package definitions, rerun `./klepkgw klepkg:check`,
  `./klepkgw klepkg:generate`, and the relevant `./klepkgw bundle:build`.

The committed repository configuration does not include `repositories.lock`
until initialization has succeeded. `./klepkgw klepkg:check` and
`./klepkgw klepkg:generate` require the lock and the materialized repository, so
run `./klepkgw klepkg:init` first and commit the resulting `repositories.lock`.
