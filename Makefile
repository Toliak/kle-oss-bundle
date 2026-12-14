SHELL := /bin/sh

BUNDLE_DIR := $(CURDIR)
include bootstrap.mk

KLEPKG := $(BUNDLE_DIR)/klepkg
CONFIGURE_ARGS ?=

UNAME_M := $(shell uname -m)
ifeq ($(UNAME_M),x86_64)
KLEPKG_ARCH := amd64
KLEPKG_SHA256 := $(KLEPKG_SHA256_AMD64)
else ifeq ($(UNAME_M),aarch64)
KLEPKG_ARCH := arm64
KLEPKG_SHA256 := $(KLEPKG_SHA256_ARM64)
else ifeq ($(UNAME_M),arm64)
KLEPKG_ARCH := arm64
KLEPKG_SHA256 := $(KLEPKG_SHA256_ARM64)
else
KLEPKG_ARCH := unsupported
KLEPKG_SHA256 :=
endif

UPDATE_ARG :=
ifeq ($(UPDATE),1)
UPDATE_ARG := --update
endif

TARGET_ARG :=
ifneq ($(strip $(TARGET)),)
TARGET_ARG := TARGET="$(TARGET)"
endif

.PHONY: help init configure verify generate build clean bootstrap require-klepkg
.DEFAULT_GOAL := help

help:
	@printf '%s\n' \
		'kle-oss-bundle' \
		'' \
		'Usage:' \
		'  make init                                Download/verify the tool and materialize repositories' \
		'  make configure                           Collect environment values' \
		'  make verify                              Validate the bundle offline' \
		'  make generate                            Write generated/Makefile' \
		'  make build PACKAGE=<name> [TARGET=<name>]  Build a package' \
		'  make clean                               Remove build, out, and generated outputs' \
		'' \
		'Variables:' \
		'  UPDATE=1                    Refresh locked repository revisions during init' \
		'  CONFIGURE_ARGS=...          Extra arguments for klepkg configure, e.g. --answers FILE' \
		'  KLEPKG_BASE_URL=...         Override the tool release URL' \
		'  KLEPKG_SHA256_<ARCH>=...    Override the expected tool hash'

bootstrap:
	@set -eu; \
	test "$(KLEPKG_ARCH)" != unsupported || { echo "klepkg: unsupported host architecture \"$(UNAME_M)\"; supported: x86_64, aarch64, arm64" >&2; exit 1; }; \
	test -n "$(KLEPKG_SHA256)" || { echo "klepkg: no SHA-256 is configured for linux-$(KLEPKG_ARCH) in bootstrap.mk" >&2; exit 1; }; \
	command -v curl >/dev/null 2>&1 || { echo "klepkg: curl is required to download the tool" >&2; exit 1; }; \
	command -v sha256sum >/dev/null 2>&1 || { echo "klepkg: sha256sum is required to verify the tool" >&2; exit 1; }; \
	if [ -x "$(KLEPKG)" ] && printf '%s  %s\n' "$(KLEPKG_SHA256)" "$(KLEPKG)" | sha256sum -c - >/dev/null 2>&1; then exit 0; fi; \
	asset="klepkg-$(KLEPKG_VERSION)-linux-$(KLEPKG_ARCH)"; \
	echo "Downloading $$asset"; \
	tmp="$(KLEPKG).tmp.$$$$"; \
	trap 'rm -f "$$tmp"' EXIT HUP INT TERM; \
	curl -fsSL "$(KLEPKG_BASE_URL)/$$asset" -o "$$tmp"; \
	printf '%s  %s\n' "$(KLEPKG_SHA256)" "$$tmp" | sha256sum -c -; \
	chmod 0755 "$$tmp"; \
	mv -f "$$tmp" "$(KLEPKG)"; \
	trap - EXIT HUP INT TERM

require-klepkg:
	@test -x "$(KLEPKG)" || { echo "klepkg is not installed; run 'make init' first" >&2; exit 2; }
	@printf '%s  %s\n' "$(KLEPKG_SHA256)" "$(KLEPKG)" | sha256sum -c - >/dev/null 2>&1 || { echo "klepkg: installed tool does not match the pinned SHA-256 in bootstrap.mk; run 'make init' again" >&2; exit 2; }

init: bootstrap
	"$(KLEPKG)" init $(UPDATE_ARG)

configure: require-klepkg
	"$(KLEPKG)" configure $(CONFIGURE_ARGS)

verify: require-klepkg
	"$(KLEPKG)" check

generate: require-klepkg
	"$(KLEPKG)" generate

build:
	@test -n "$(strip $(PACKAGE))" || { echo "PACKAGE is required: make build PACKAGE=<name> [TARGET=<name>]" >&2; exit 2; }
	@test -f "$(BUNDLE_DIR)/generated/Makefile" || { echo "generated/Makefile is missing; run 'make generate' first" >&2; exit 2; }
	$(MAKE) -f generated/Makefile build PACKAGE="$(PACKAGE)" $(TARGET_ARG)

clean:
	rm -rf "$(BUNDLE_DIR)/build" "$(BUNDLE_DIR)/out" "$(BUNDLE_DIR)/generated"
