# --------------------------------------------------------------------
# !\file packages.mk
# !\brief Read package settings and compute the selected dependency graph.
# Copyright (c) 2026. Colin J.D. Stewart. All rights reserved
# --------------------------------------------------------------------
_ms_units := $(if $(strip $(PACKAGES)),$(PACKAGES),$(PROJECT))
_ms_selected := $(if $(strip $(PACKAGE)),$(PACKAGE),$(_ms_units))
_ms_settings := PROJECT TEST_DIR TEST_EXCLUDE TEST_CPPFLAGS TEST_LDLIBS TEST_ARGS CC CXX AR BUILD_EXE BUILD_STATIC BUILD_SHARED SRC_DIR INC_DIR EXCLUDE STANDARD C_STANDARD CPPFLAGS CFLAGS CXXFLAGS LDFLAGS LDLIBS PUBLIC_LDLIBS PUBLIC_CPPFLAGS
_ms_undefined := $(foreach v,$(_ms_settings),$(if $(filter undefined,$(origin $v)),$v))
$(foreach v,$(_ms_settings),$(eval _ms_default.$v := $$($v)))
_ms_reset = $(foreach v,$(_ms_settings),$(if $(filter $v,$(_ms_undefined)),$(eval undefine $v),$(eval $v := $$(_ms_default.$v))))
_ms_file = $(firstword $(wildcard packages/$1/makefile packages/$1/Makefile))

# Each include inherits a fresh copy of the root defaults. Capture expanded flag
# values directly from Make variables so recipe text is never parsed as rules.
define _ms_read
$(if $(PACKAGES),$(call _ms_reset)$(if $(call _ms_file,$1),$(eval include $(call _ms_file,$1)),$(error Missing makefile for package '$1')))
$(foreach v,$(_ms_settings),$(eval _ms.$1.$v := $$($v)))
$(eval _ms.$1.dir := $(if $(PACKAGES),packages/$1/))
$(eval _ms.$1.out := $(_ms_output)/$1)
$(call _ms_validate,path,$(_ms.$1.SRC_DIR))
$(eval _ms.$1.work := $(_ms.$1.dir)$(_ms.$1.SRC_DIR)/bld/$(_ms_work_profile)$(if $(PACKAGES),,/.work/$1))
$(eval _ms.$1.old_work := $(if $(PACKAGES),packages/$1/bld,bld)/$(_ms_work_profile)$(if $(PACKAGES),,/.work/$1))
$(eval _ms.$1.requires := $$(PACKAGE_$1_REQUIRES))
endef
$(foreach u,$(_ms_units),$(call _ms_read,$u))
$(if $(PACKAGES),$(call _ms_reset))

# Keep the last occurrence in a diamond, placing providers after their consumers
# in the static linker input list.
_ms_walk = $(if $(filter $1,$2),$(error Package cycle: $(strip $2 $1)))$(if $(filter $(_ms_units),$1),,$(error Unknown package in chain: $(strip $2 $1)))$1 $(foreach d,$(_ms.$1.requires),$(call _ms_walk,$d,$2 $1))
_ms_last = $(if $(strip $1),$(if $(filter $(firstword $1),$(wordlist 2,$(words $1),$1)),,$(firstword $1)) $(call _ms_last,$(wordlist 2,$(words $1),$1)))
$(foreach u,$(_ms_units),$(eval _ms.$u.deps := $(strip $(call _ms_last,$(filter-out $u,$(call _ms_walk,$u,))))))
