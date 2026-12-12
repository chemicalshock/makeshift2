# --------------------------------------------------------------------
# !\file gnu.mk
# !\brief GCC and Clang driver selection and profile flags.
# Copyright (c) 2026. Colin J.D. Stewart. All rights reserved
# --------------------------------------------------------------------
# Preserve the user's tool commands, replacing only Make's built-in defaults.
ifeq ($(TOOLCHAIN),clang)
_ms_cc := clang
_ms_cxx := clang++
else
_ms_cc := gcc
_ms_cxx := g++
endif
ifneq ($(filter default undefined,$(origin CC)),)
CC := $(_ms_cc)
endif
ifneq ($(filter default undefined,$(origin CXX)),)
CXX := $(_ms_cxx)
endif
AR ?= ar

_ms_profile.debug := -O0 -g
_ms_profile.release := -O2 -DNDEBUG

_ms_tool = $(if $(shell command -v $(call _ms_quote,$(firstword $1)) 2>/dev/null),,$(error Missing tool '$1' for $u))
