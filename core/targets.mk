# --------------------------------------------------------------------
# !\file targets.mk
# !\brief Register the requested units in one GNU Make graph.
# Copyright (c) 2026. Colin J.D. Stewart. All rights reserved
# --------------------------------------------------------------------
.DELETE_ON_ERROR:
.PHONY: _ms_force exe static shared rebuild
_ms_force:
.PHONY: _ms_before test
_ms_before:
ifneq ($(strip $(_ms_pre)),)
	@$(_ms_pre)
endif

include $(_makeshift_dir)modules/installation.mk
ifneq ($(strip $(filter uninstall clean rebuild,$(MAKECMDGOALS))),)
ifneq ($(words $(MAKECMDGOALS)),1)
ifneq ($(strip $(filter-out clean help,$(MAKECMDGOALS))),)
$(error Run clean, uninstall and rebuild separately from other targets)
endif
endif
endif
clean:
	@$(foreach u,$(_ms_selected),$(_ms_helper) clean $(_ms.$u.work) $(_ms.$u.out) $(_ms.$u.old_work) && ) :
ifeq ($(strip $(PACKAGE)),)
	@$(_ms_helper) clean-archives $(_ms_dist) bld/$(_ms_work_profile)/.dist
endif
rebuild:
	+@$(MAKE) -f $(call _ms_quote,$(firstword $(MAKEFILE_LIST))) clean
	+@$(MAKE) -f $(call _ms_quote,$(firstword $(MAKEFILE_LIST))) all

ifneq ($(filter-out uninstall clean rebuild help,$(or $(MAKECMDGOALS),all)),)
_ms_named := $(filter $(PACKAGES),$(MAKECMDGOALS))
ifneq ($(_ms_named),)
ifneq ($(strip $(PACKAGE)),)
$(error Select packages with either PACKAGE or named targets)
endif
_ms_selected := $(sort $(_ms_named))
endif
_ms_requested := $(_ms_selected)
_ms_active := $(sort $(foreach u,$(_ms_requested),$u $(_ms.$u.deps)))
$(foreach u,$(_ms_active),$(eval include $(_makeshift_dir)modules/sources.mk))
_ms_pic_providers := $(sort $(foreach u,$(_ms_active),$(if $(_ms.$u.shared),$(_ms.$u.deps))))
include $(_makeshift_dir)modules/database.mk
$(foreach u,$(_ms_active),$(eval include $(_makeshift_dir)modules/compiler.mk)$(eval include $(_makeshift_dir)modules/linker.mk)$(if $(_ms_testing),$(eval include $(_makeshift_dir)modules/testing.mk)))
ifneq ($(filter test,$(MAKECMDGOALS)),)
ifeq ($(strip $(_ms_tests)),)
test:
	@echo 'No C or C++ tests or system test runners found. Set TEST_DIR to select a test directory.' >&2
	@exit 1
endif
endif

all: $(if $(PACKAGES),$(_ms_selected),$(_ms.$(PROJECT).products))
ifneq ($(strip $(_ms_post)),)
all:
	@$(_ms_post)
endif
exe: $(foreach u,$(_ms_selected),$(_ms.$u.exe))
static: $(foreach u,$(_ms_selected),$(_ms.$u.static))
shared: $(foreach u,$(_ms_selected),$(_ms.$u.shared))
endif
