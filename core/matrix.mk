# -------------------------------------------------------------
#
#!\file matrix.mk
#!\brief Evaluate project and package settings afresh for each requested target.
#!\author Colin J.D. Stewart
#
# -------------------------------------------------------------
#
#           Copyright (c) 2026. Colin J.D. Stewart.
#                   All rights reserved
#
# -------------------------------------------------------------

_ms_goals := $(or $(MAKECMDGOALS),all)
_ms_supported := all exe static shared package clean rebuild $(PACKAGES)
ifneq ($(filter-out $(_ms_supported),$(_ms_goals)),)
$(error TARGETS supports only $(_ms_supported). Run other goals for one profile)
endif
ifneq ($(filter clean rebuild,$(_ms_goals)),)
ifneq ($(words $(_ms_goals)),1)
$(error Run clean and rebuild separately from other targets)
endif
endif

# Serialise profiles so project hooks can share generated sources. Each Make
# inherits the jobserver for parallel compilation within the profile.
_ms_build_profile = $(MAKE) -f $(call _ms_quote,$(firstword $(MAKEFILE_LIST))) TARGETS= \
    TARGET_PLATFORM=$(firstword $(subst -, ,$1)) TARGET_ARCH=$(word 2,$(subst -, ,$1)) \
    $(if $(_makeshift_build),$(call _ms_quote,_ms_resolved_root=$(CURDIR))) $(foreach goal,$(_ms_goals),$(call _ms_quote,$(goal)))

.PHONY: $(_ms_goals) _ms_matrix
$(_ms_goals): _ms_matrix
_ms_matrix:
	+@$(foreach profile,$(_ms_profiles),$(call _ms_build_profile,$(profile)) && ) :
