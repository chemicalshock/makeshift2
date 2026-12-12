# --------------------------------------------------------------------
# !\file installation.mk
# !\brief Stage selected outputs and retain ownership across make clean.
# Copyright (c) 2026. Colin J.D. Stewart. All rights reserved
# --------------------------------------------------------------------
PREFIX ?= /usr/local
INSTALL_HEADERS ?= 1
_ms_installer = sh $(call _ms_quote,$(_ms_tools)/install-products.sh) $@ $(call _ms_quote,$(DESTDIR)) $(call _ms_quote,$(PREFIX)) $(PROJECT)
.PHONY: install uninstall
uninstall:
	@$(_ms_installer) $(_ms_selected)
ifneq ($(filter install package,$(MAKECMDGOALS)),)
$(call _ms_choice,INSTALL_HEADERS,0 1)
_ms_install_inputs = $(foreach u,$(_ms_selected),$u $(if $(filter 1,$(INSTALL_HEADERS)),$(_ms.$u.inc),-) $(or $(_ms.$u.exe),-) $(or $(_ms.$u.static),-) $(or $(_ms.$u.shared),-))
endif

install: all
	@$(_ms_installer) $(_ms_install_inputs)

.PHONY: package
ifneq ($(filter package,$(MAKECMDGOALS)),)
ifneq ($(strip $(VERSION)),)
$(call _ms_validate,name,$(VERSION))
endif
_ms_archive_name = $(_ms_output)/.dist/$(PROJECT)$(if $(VERSION),-$(VERSION))$(foreach p,$(or $(PACKAGE),$(_ms_named)),-$p).tar.gz
# Avoid inserting spaces between selected package names.
_ms_space := $(subst ,, )
_ms_archive = $(subst $(_ms_space),,$(_ms_archive_name))
package: all
	@$(_ms_helper) prepare $(_ms_output)/.dist
	@sh $(call _ms_quote,$(_ms_tools)/install-products.sh) package $(_ms_archive) / $(PROJECT) $(_ms_install_inputs)
endif
