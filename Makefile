SHELL := /bin/sh
.ONESHELL:
.SHELLFLAGS := -eu -c

BUNDLE_DIR := $(CURDIR)
BOOTSTRAP_IMAGE ?= quay.io/podman/stable@sha256:b778e796a6b659fd6eb7e02499f12da6a39ff2a8369c75ef435e7c703ffdd78f
KLEPKG_VERSION ?= v0.1.0
KLEPKG_BASE_URL ?= https://github.com/toliak/klepkg/releases/download/$(KLEPKG_VERSION)
PODMAN ?= podman
CONFIGURE_ARGS ?=

TOOL := $(BUNDLE_DIR)/.tool/klepkg

UNAME_M := $(shell uname -m)
ifeq ($(UNAME_M),x86_64)
ARCH := amd64
else ifeq ($(UNAME_M),aarch64)
ARCH := arm64
else ifeq ($(UNAME_M),arm64)
ARCH := arm64
else
$(error unsupported host architecture "$(UNAME_M)"; supported: x86_64, aarch64, arm64)
endif

UPDATE_ARG :=
ifeq ($(UPDATE),1)
UPDATE_ARG := --update
endif

TARGET_ARG :=
ifneq ($(strip $(TARGET)),)
TARGET_ARG := TARGET="$(TARGET)"
endif

.PHONY: help init configure verify generate build clean
.DEFAULT_GOAL := help

help:
	@printf '%s\n' \
		'kle-oss-bundle' \
		'' \
		'Usage:' \
		'  make init                                Acquire the tool, configure if needed, materialize repositories' \
		'  make configure                           Collect environment values' \
		'  make verify                              Validate the bundle offline' \
		'  make generate                            Write generated/Makefile' \
		'  make build PACKAGE=<name> [TARGET=<name>]  Build a package' \
		'  make clean                               Remove build, out, and generated outputs' \
		'' \
		'Variables:' \
		'  UPDATE=1                 Refresh locked repository revisions during init' \
		'  KLEPKG_VERSION=...       Override the pinned tool version' \
		'  KLEPKG_BASE_URL=...      Override the tool release base URL' \
		'  BOOTSTRAP_IMAGE=...      Override the pinned bootstrap image' \
		'  CONFIGURE_ARGS=...       Extra arguments for klepkg configure, e.g. --answers FILE'

init:
	@mkdir -p "$(BUNDLE_DIR)/.tool"
	$(PODMAN) run --rm --userns=keep-id -i \
		-e GITHUB_TOKEN \
		-e HOME=/tmp \
		-v "$(BUNDLE_DIR):/bundle:Z" \
		-w /bundle \
		"$(BOOTSTRAP_IMAGE)" \
		sh -eu -s <<-'KLEPKG_INIT'
	bundle=/bundle
	tool="$$bundle/.tool/klepkg"
	init_token=$${GITHUB_TOKEN:-}
	unset GITHUB_TOKEN
	if [ ! -x "$$tool" ]; then
	  tmp="$$bundle/.tool/.download.$$$$"
	  rm -rf "$$tmp"
	  mkdir -p "$$tmp"
	  trap 'rm -rf "$$tmp"' EXIT
	  asset="klepkg-$(KLEPKG_VERSION)-linux-$(ARCH)"
	  fetch() {
	    if command -v curl >/dev/null 2>&1; then
	      curl -fsSL "$$1" -o "$$2"
	    elif command -v wget >/dev/null 2>&1; then
	      wget -qO "$$2" "$$1"
	    else
	      echo "klepkg: curl or wget is required in the bootstrap image" >&2
	      exit 1
	    fi
	  }
	  echo "Downloading $$asset"
	  fetch "$(KLEPKG_BASE_URL)/$$asset" "$$tmp/$$asset"
	  fetch "$(KLEPKG_BASE_URL)/SHA256SUMS" "$$tmp/SHA256SUMS"
	  want=$$(awk -v name="$$asset" '{ f=$$2; sub(/^\*/, "", f); sub(/^\.\//, "", f); if (f == name) { print $$1; exit } }' "$$tmp/SHA256SUMS")
	  if [ -z "$$want" ]; then
	    echo "klepkg: $$asset is not listed in SHA256SUMS" >&2
	    exit 1
	  fi
	  got=$$(sha256sum "$$tmp/$$asset" | awk '{ print $$1 }')
	  if [ "$$got" != "$$want" ]; then
	    echo "klepkg: checksum mismatch for $$asset" >&2
	    echo "klepkg: expected $$want, got $$got" >&2
	    exit 1
	  fi
	  chmod 0755 "$$tmp/$$asset"
	  mv -f "$$tmp/$$asset" "$$tool"
	  rm -rf "$$tmp"
	  trap - EXIT
	fi
	if [ ! -f "$$bundle/.bundle/config.yaml" ]; then
	  "$$tool" configure --defaults
	fi
	if [ -n "$$init_token" ]; then
	  export GITHUB_TOKEN="$$init_token"
	fi
	"$$tool" init $(UPDATE_ARG)
	KLEPKG_INIT

configure:
	@test -x "$(TOOL)" || { echo "klepkg is not installed; run 'make init' first" >&2; exit 2; }
	$(PODMAN) run --rm --userns=keep-id --network none -i \
		-e HOME=/tmp \
		-v "$(BUNDLE_DIR):/bundle:Z" \
		-w /bundle \
		"$(BOOTSTRAP_IMAGE)" \
		/bundle/.tool/klepkg configure $(CONFIGURE_ARGS)

verify:
	@test -x "$(TOOL)" || { echo "klepkg is not installed; run 'make init' first" >&2; exit 2; }
	$(PODMAN) run --rm --userns=keep-id --network none \
		-e HOME=/tmp \
		-v "$(BUNDLE_DIR):/bundle:ro,Z" \
		-w /bundle \
		"$(BOOTSTRAP_IMAGE)" \
		/bundle/.tool/klepkg check

generate:
	@test -x "$(TOOL)" || { echo "klepkg is not installed; run 'make init' first" >&2; exit 2; }
	$(PODMAN) run --rm --userns=keep-id --network none \
		-e HOME=/tmp \
		-v "$(BUNDLE_DIR):/bundle:Z" \
		-w /bundle \
		"$(BOOTSTRAP_IMAGE)" \
		/bundle/.tool/klepkg generate

build:
	@test -n "$(strip $(PACKAGE))" || { echo "PACKAGE is required: make build PACKAGE=<name> [TARGET=<name>]" >&2; exit 2; }
	@test -f "$(BUNDLE_DIR)/generated/Makefile" || { echo "generated/Makefile is missing; run 'make generate' first" >&2; exit 2; }
	$(MAKE) -f generated/Makefile build PACKAGE="$(PACKAGE)" $(TARGET_ARG)

clean:
	rm -rf "$(BUNDLE_DIR)/build" "$(BUNDLE_DIR)/out" "$(BUNDLE_DIR)/generated"
