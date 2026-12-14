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

## Workflow

1. `make init` starts one bootstrap container with the bundle mounted
   read-write. Inside it, `klepkg-<version>-linux-<arch>` and `SHA256SUMS` are
   downloaded from the release URL, the checksum is verified before the binary
   is installed under `.tool/`, `klepkg configure --defaults` runs only when
   `.bundle/config.yaml` is missing, and `klepkg init` materializes the declared
   repositories under `.packages/` and writes `repositories.lock`.
2. `make configure` reruns the environment-value dialog and updates
   `.bundle/config.yaml` (and `.bundle/config.secrets` when secret values are
   provided).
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
| `init` | Make starts the pinned bootstrap container | Download/verify/install `klepkg`, configure if needed, materialize repositories, write lock |
| `configure` | Make starts the bootstrap container | Collect and validate environment values, offline |
| `verify` | Make starts the bootstrap container | Validate everything, offline |
| `generate` | Make starts the bootstrap container | Resolve the graph, write `generated/Makefile`, offline |
| `build` | Make runs `generated/Makefile`, which invokes Podman | Build and package each node |

No Git, curl, YAML parsing, or `klepkg` execution happens on the host.

## Tool release URL

The tool version is pinned by `KLEPKG_VERSION` (default `v0.1.0`). The default
`KLEPKG_BASE_URL` points at the GitHub release for that tag and must contain:

- `klepkg-$(KLEPKG_VERSION)-linux-amd64`;
- `klepkg-$(KLEPKG_VERSION)-linux-arm64`;
- `SHA256SUMS`.

`make init` requires a reachable release that provides these assets together
with matching checksums. Until such a release is published, initialization
cannot complete. To test against locally hosted artifacts, serve them over HTTP
and point `KLEPKG_BASE_URL` at a URL reachable from inside the bootstrap
container, for example:

```sh
make init KLEPKG_BASE_URL=http://host.containers.internal:8000
```

Keep the directory layout identical: the binary asset name and `SHA256SUMS` are
looked up directly beneath the base URL.

## Configuration and secrets

`configure.yaml` contains definitions only. `GITHUB_TOKEN` is an optional secret
used during initialization; no secret value belongs in committed files.
Non-secret answers are written to `.bundle/config.yaml`. Secret answers are
written to `.bundle/config.secrets` with mode `0600`. Both paths are ignored by
Git. Secrets are never written into generated Makefiles, build manifests, or
logs.

During `make init`, `GITHUB_TOKEN` is passed into the container as an
environment variable for the initialization duration only. It is not copied into
the bundle by this Makefile.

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
- Reset configuration answers: remove `.bundle/` and run `make configure` or
  `make init`.
- Remove build outputs: `make clean`.
- After changing package definitions, rerun `make verify`, `make generate`, and
  the relevant `make build`.

The committed repository configuration does not include `repositories.lock`
until initialization has succeeded. `make verify` and `make generate` require
the lock and the materialized repository, so run `make init` first and commit the
resulting `repositories.lock`.
