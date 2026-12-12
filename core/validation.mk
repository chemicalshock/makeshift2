# --------------------------------------------------------------------
# !\file validation.mk
# !\brief Validate settings before constructing Make rules.
# Copyright (c) 2026. Colin J.D. Stewart. All rights reserved
# --------------------------------------------------------------------
_ms_choice = $(if $(and $(filter 1,$(words $($1))),$(filter $2,$($1))),,$(error $1 must be one of $2))
$(call _ms_choice,MODE,debug release)
$(call _ms_choice,TOOLCHAIN,gcc clang)
$(call _ms_choice,TARGET_PLATFORM,linux darwin windows)
_ms_validate = $(if $(shell $(_ms_helper) validate $1 $(call _ms_quote,$2) && printf ok),,$(error Invalid $1 '$2'))
$(call _ms_validate,path,$(BUILD_DIR))
$(call _ms_validate,name,$(TARGET_ARCH))
$(call _ms_validate,name,$(PROJECT))
ifneq ($(strip $(PACKAGES)),)
$(foreach p,$(PACKAGES),$(call _ms_validate,name,$p))
ifneq ($(words $(PACKAGES)),$(words $(sort $(PACKAGES))))
$(error Duplicate package in PACKAGES)
endif
ifneq ($(filter all clean help deps test compdb compile_commands.json install uninstall package exe static shared rebuild $(_makeshift_admin),$(PACKAGES)),)
$(error Package name conflicts with a public target)
endif
endif
ifneq ($(strip $(PACKAGE)),)
$(foreach p,$(PACKAGE),$(call _ms_validate,name,$p))
ifneq ($(filter-out $(PACKAGES),$(PACKAGE)),)
$(error Unknown package in PACKAGE=$(PACKAGE))
endif
endif
