SHELL := /bin/sh
.ONESHELL:
.SHELLFLAGS := -eu -c

BUNDLE_DIR := $(CURDIR)
KLEPKG_RUNNER ?= container
CONFIGURE_ARGS ?=

UPDATE_ARG :=
ifeq ($(UPDATE),1)
UPDATE_ARG := --update
endif

TARGET_ARG :=
ifneq ($(strip $(TARGET)),)
TARGET_ARG := TARGET="$(TARGET)"
endif

export KLEPKG_RUNNER

.PHONY: help init configure verify generate build clean
.DEFAULT_GOAL := help

help:
	@printf '%s\n' \
		'kle-oss-bundle' \
		'' \
		'Usage:' \
		'  make init                                Acquire the tool and materialize repositories' \
		'  make configure                           Collect environment values' \
		'  make verify                              Validate the bundle offline' \
		'  make generate                            Write generated/Makefile' \
		'  make build PACKAGE=<name> [TARGET=<name>]  Build a package' \
		'  make clean                               Remove build, out, and generated outputs' \
		'' \
		'Variables:' \
		'  UPDATE=1                 Refresh locked repository revisions during init' \
		'  KLEPKG_RUNNER=direct     Run klepkg directly instead of through the bootstrap container' \
		'  CONFIGURE_ARGS=...       Extra arguments for klepkg configure, e.g. --answers FILE'

init:
	KLEPKG_RUNNER="$(KLEPKG_RUNNER)" "$(BUNDLE_DIR)/scripts/klepkg" init $(UPDATE_ARG)

configure:
	KLEPKG_RUNNER="$(KLEPKG_RUNNER)" "$(BUNDLE_DIR)/scripts/klepkg" configure $(CONFIGURE_ARGS)

verify:
	KLEPKG_RUNNER="$(KLEPKG_RUNNER)" "$(BUNDLE_DIR)/scripts/klepkg" check

generate:
	KLEPKG_RUNNER="$(KLEPKG_RUNNER)" "$(BUNDLE_DIR)/scripts/klepkg" generate

build:
	@test -n "$(strip $(PACKAGE))" || { echo "PACKAGE is required: make build PACKAGE=<name> [TARGET=<name>]" >&2; exit 2; }
	@test -f "$(BUNDLE_DIR)/generated/Makefile" || { echo "generated/Makefile is missing; run 'make generate' first" >&2; exit 2; }
	$(MAKE) -f generated/Makefile build PACKAGE="$(PACKAGE)" $(TARGET_ARG)

clean:
	rm -rf "$(BUNDLE_DIR)/build" "$(BUNDLE_DIR)/out" "$(BUNDLE_DIR)/generated"
