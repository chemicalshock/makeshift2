# --------------------------------------------------------------------
# !\file configuration.mk
# !\brief Project-wide build settings and host defaults.
# Copyright (c) 2026. Colin J.D. Stewart. All rights reserved
# --------------------------------------------------------------------
PROJECT ?= $(shell basename "$$PWD")
BUILD_DIR ?= build
MODE ?= debug
SRC_DIR ?= src
STANDARD ?= c++20
C_STANDARD ?= c17

_ms_host := $(shell uname -s)
_ms_machine := $(shell uname -m)
_ms_platform := $(if $(filter Linux,$(_ms_host)),linux,$(if $(filter Darwin,$(_ms_host)),darwin,$(if $(filter MINGW% MSYS%,$(_ms_host)),windows)))

# An explicit platform selects one build even if the project lists several.
_ms_targets := $(strip $(TARGETS))
ifeq ($(origin TARGET_PLATFORM),command line)
ifeq ($(origin TARGETS),command line)
ifneq ($(_ms_targets),)
$(error Choose TARGETS or TARGET_PLATFORM on the command line)
endif
endif
_ms_targets :=
endif
ifneq ($(_ms_targets),)
_ms_native := $(_ms_platform)-$(_ms_machine)
_ms_profiles := $(patsubst native,$(_ms_native),$(patsubst windows,windows-x86_64,$(_ms_targets)))
ifeq ($(_ms_platform),linux)
_ms_profiles := $(patsubst linux,$(_ms_native),$(_ms_profiles))
endif
ifneq ($(filter-out $(_ms_native) windows-x86_64 windows-i686,$(_ms_profiles)),)
$(error Invalid TARGETS. Choose native, $(_ms_native), windows, windows-x86_64 or windows-i686)
endif
ifneq ($(words $(_ms_profiles)),$(words $(sort $(_ms_profiles))))
$(error Duplicate profile in TARGETS)
endif

# Keep single-target builds in the ordinary graph, including tests and custom goals.
ifeq ($(words $(_ms_profiles)),1)
TARGET_PLATFORM := $(firstword $(subst -, ,$(_ms_profiles)))
TARGET_ARCH := $(word 2,$(subst -, ,$(_ms_profiles)))
endif
endif

TARGET_PLATFORM ?= $(_ms_platform)
TARGET_ARCH ?= $(_ms_machine)
TOOLCHAIN ?= $(if $(findstring clang,$(CC) $(CXX)),clang,gcc)

_ms_profile_dir := $(TARGET_PLATFORM)-$(TARGET_ARCH)/$(TOOLCHAIN)/$(MODE)
_ms_output := $(BUILD_DIR)/$(_ms_profile_dir)
_ms_work_profile := $(if $(filter-out build,$(BUILD_DIR)),.outputs/$(BUILD_DIR)/)$(_ms_profile_dir)
_ms_dist := $(_ms_output)/.dist
_ms_tools := $(_makeshift_dir)tools
_ms_quiet := $(if $(filter 1,$(VERBOSE)),,@)
_ms_quote = '$(subst ','"'"',$(1))'
_ms_helper = sh $(call _ms_quote,$(_ms_tools)/build.sh)
