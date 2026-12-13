# --------------------------------------------------------------------
# !\file makeshift.mk
# !\brief Prepare project dependencies before Make evaluates build rules.
# Copyright (c) 2026. Colin J.D. Stewart. All rights reserved
# --------------------------------------------------------------------
ifndef _makeshift_loaded
_makeshift_loaded := 1
_makeshift_dir := $(dir $(lastword $(MAKEFILE_LIST)))
_makeshift_admin := deps-list deps-check deps-clean deps-lock deps-update
ifneq ($(filter deps-clean deps-lock deps-update,$(MAKECMDGOALS)),)
ifneq ($(words $(MAKECMDGOALS)),1)
$(error Run dependency changes separately from other targets)
endif
endif
_makeshift_build := $(filter-out clean uninstall rebuild help $(_makeshift_admin),$(or $(MAKECMDGOALS),all))

_makeshift_options := $(if $(filter 1,$(DEPS_OFFLINE)),--offline) \
    $(if $(filter 1,$(DEPS_NO_LOCAL)),--no-local) \
    $(if $(filter 1,$(DEPS_FROZEN)),--frozen) \
    $(if $(filter 1,$(DEPS_ALLOW_LOCAL)),--allow-local)

# Resolve once, including under -j. Keep manifest data out of Make expressions.
ifneq ($(_makeshift_build),)
ifneq ($(wildcard .deps),)
ifeq ($(findstring n,$(firstword -$(MAKEFLAGS)))$(findstring q,$(firstword -$(MAKEFLAGS))),)
ifneq ($(_ms_resolved_root),$(CURDIR))
ifndef _makeshift_prepared
_makeshift_status := $(shell sh '$(_makeshift_dir)tools/deps/deps.sh' resolve $(_makeshift_options) >&2 && printf ok)
ifneq ($(_makeshift_status),ok)
$(error Makeshift2 could not prepare dependencies)
endif
endif
endif
endif
endif
endif

.PHONY: all deps clean help $(_makeshift_admin)
all: deps
deps:
clean:
$(_makeshift_admin):
	@sh '$(_makeshift_dir)tools/deps/deps.sh' $(patsubst deps-%,%,$@) $(if $(filter deps-update,$@),$${DEP:+"$$DEP"}) $(_makeshift_options)
help:
	@printf '%s\n' \
	    'make deps    Prepare dependencies from .deps' \
	    'make all     Build enabled products (default)' \
	    'make exe, static or shared to select a product type' \
	    'make clean or rebuild for the selected profile' \
	    'make test    Compile and run tests under tst/' \
	    'make compdb  Generate compile_commands.json' \
	    'make install or uninstall with PREFIX and DESTDIR' \
	    'make package Archive selected products and headers' \
	    'Options: MODE=debug|release TOOLCHAIN=gcc|clang PACKAGE=name VERBOSE=1' \
	    'Cross-build: make TARGET_PLATFORM=windows or make TARGETS="native windows"' \
	    'Project dependency commands include $(_makeshift_admin)'

# Dependency-only commands do not require a toolchain or package configuration.
ifneq ($(filter-out deps help $(_makeshift_admin),$(or $(MAKECMDGOALS),all)),)
include $(_makeshift_dir)core/configuration.mk
ifneq ($(word 2,$(_ms_profiles)),)
include $(_makeshift_dir)core/matrix.mk
else
include $(_makeshift_dir)core/platform.mk
include $(_makeshift_dir)core/validation.mk
include $(_makeshift_dir)toolchains/gnu.mk
_ms_pre := $(PRE_BUILD)
_ms_post := $(POST_BUILD)
include $(_makeshift_dir)modules/packages.mk
include $(_makeshift_dir)core/targets.mk
endif
endif
endif
