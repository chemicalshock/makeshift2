# --------------------------------------------------------------------
# !\file gnu.mk
# !\brief GCC and Clang driver selection and profile flags.
# Copyright (c) 2026. Colin J.D. Stewart. All rights reserved
# --------------------------------------------------------------------
# Windows cross-builds need target drivers even when both machines use x86_64.
ifneq ($(_ms_windows_cross),)
_ms_win_arch := $(if $(filter i386 i486 i586 i686 x86,$(TARGET_ARCH)),i686,$(TARGET_ARCH))
CROSS_COMPILE ?= $(_ms_win_arch)-w64-mingw32-

# A host CC or CXX inherited from the shell can otherwise produce an ELF .exe.
define _ms_check_target
$(eval _ms_machine_id := $(shell $1 -dumpmachine))
$(if $(filter $(_ms_win_arch)-%,$(_ms_machine_id)),,$(error $1 targets '$(_ms_machine_id)', expected $(_ms_win_arch)))
$(if $(or $(findstring mingw,$(_ms_machine_id)),$(findstring windows,$(_ms_machine_id))),,$(error $1 does not target Windows))
endef
endif

# Preserve the user's tool commands, replacing only Make's built-in defaults.
ifeq ($(TOOLCHAIN),clang)
_ms_cc := clang
_ms_cxx := clang++
else
_ms_cc := gcc
_ms_cxx := g++
endif
ifneq ($(filter default undefined,$(origin CC)),)
CC := $(if $(_ms_windows_cross),$(CROSS_COMPILE))$(_ms_cc)
endif
ifneq ($(filter default undefined,$(origin CXX)),)
CXX := $(if $(_ms_windows_cross),$(CROSS_COMPILE))$(_ms_cxx)
endif
ifneq ($(filter default undefined,$(origin AR)),)
AR := $(if $(_ms_windows_cross),$(CROSS_COMPILE))ar
endif

_ms_profile.debug := -O0 -g
_ms_profile.release := -O2 -DNDEBUG

_ms_tool = $(if $(shell command -v $(call _ms_quote,$(firstword $1)) 2>/dev/null),,$(error Missing tool '$1' for $u))
