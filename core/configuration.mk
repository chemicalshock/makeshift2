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
TARGET_PLATFORM ?= $(_ms_platform)
TARGET_ARCH ?= $(_ms_machine)
TOOLCHAIN ?= $(if $(findstring clang,$(CC) $(CXX)),clang,gcc)

_ms_profile_dir := $(TARGET_PLATFORM)-$(TARGET_ARCH)/$(TOOLCHAIN)/$(MODE)
_ms_output := $(BUILD_DIR)/$(_ms_profile_dir)
_ms_work_profile := $(if $(filter-out build,$(BUILD_DIR)),.outputs/$(BUILD_DIR)/)$(_ms_profile_dir)
_ms_dist := bld/$(_ms_work_profile)/.dist
_ms_tools := $(_makeshift_dir)tools
_ms_quiet := $(if $(filter 1,$(VERBOSE)),,@)
_ms_quote = '$(subst ','"'"',$(1))'
_ms_helper = sh $(call _ms_quote,$(_ms_tools)/build.sh)
