# kle-oss-bundle

Concrete bundle for building the `ls-go` and `pinp` packages with `klepkg`. It
consumes package definitions from the external `kle-oss-packages` repository,
builds `linux/amd64` and `linux/arm64` artifacts (default `linux/amd64`), and
provides Debian `debian-amd64` and `debian-arm64` build environments.

## Quick start

```sh
./klepkgw klepkg:init --update
./klepkgw klepkg:configure
./klepkgw klepkg:check
./klepkgw klepkg:generate
./klepkgw bundle:build TARGET=linux/arm64
./klepkgw bundle:build PACKAGE=pinp TARGET=linux/arm64
./klepkgw bundle:clean
```

Artifacts are published under `out/<target>/<build-environment>/<package>/`.

## Documentation

Full tool documentation lives in the `klepkg` repository:

- [Workflow](https://github.com/toliak/klepkg/blob/master/docs/workflow.md)
- [Bundle and package format](https://github.com/toliak/klepkg/blob/master/docs/bundle-and-packages.md)
- [Configuration](https://github.com/toliak/klepkg/blob/master/docs/configuration.md)
- [Wrapper](https://github.com/toliak/klepkg/blob/master/docs/wrapper.md)
