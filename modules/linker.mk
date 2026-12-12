# --------------------------------------------------------------------
# !\file linker.mk
# !\brief Link a unit's enabled products and track changes in their inputs.
# Copyright (c) 2026. Colin J.D. Stewart. All rights reserved
# --------------------------------------------------------------------
_archived := $(call _ms_objects,obj,$(_lib))
_libraries := $(foreach d,$(_needs),$(or $(_ms.$d.static),$(_ms.$d.shared)))
_libs := $(_ms.$u.LDLIBS) $(_ms.$u.PUBLIC_LDLIBS) $(foreach d,$(_needs),$(_ms.$d.PUBLIC_LDLIBS))
_ms_driver = $(if $(filter %.cpp,$1 $(foreach d,$(_needs),$(_ms.$d.lib))),$(_ms.$u.CXX),$(_ms.$u.CC))
_dynamic := $(foreach d,$(_needs),$(if $(_ms.$d.static),,$(if $(_ms.$d.shared),$d)))
_base_link_flags := $(_ms_arch_flags) $(_ms.$u.LDFLAGS)
_link_flags := $(_base_link_flags) $(if $(strip $(_dynamic)),$(_ms_installed_path)) $(foreach d,$(_dynamic),$(call _ms_runpath,$d))
_ms.$u.exe_cmd := $(call _ms_driver,$(_lib) $(_bin)) $(_link_flags) -o $(_ms.$u.exe) $(_objects) $(_libraries) $(_libs)
_ms.$u.shared_cmd := $(call _ms_driver,$(_lib)) $(_link_flags) $(_ms_shared) $(call _ms_soname,$(_ms.$u.shared)) -o $(_ms.$u.shared) $(_pic_objects) $(_libraries) $(_libs)
_ms.$u.static_cmd := $(_ms.$u.AR) rcs $(_work)/archive.tmp $(_archived)

define _ms_product
$(_work)/.$1.inputs: private _ms_command := $$(_ms.$u.$1_cmd)
$(_work)/.$1.inputs: _ms_force | _ms_prepare_$u
	@$$(_ms_helper) signature $$@ $$(call _ms_quote,$$(_ms_command))
$(_ms.$u.$1): private _ms_command := $$(_ms.$u.$1_cmd)
$(_ms.$u.$1): $2 $(_work)/.$1.inputs
	@mkdir -p $$(@D)
	$$(if $$(filter 1,$$(VERBOSE)),,@printf '  %-8s %s\n' '$(if $(filter static,$1),Archive,Link)' '$$@')
	$$(_ms_quiet)$(if $(filter static,$1),rm -f $(_work)/archive.tmp && $$(_ms_command) && mv $(_work)/archive.tmp $$@,$$(_ms_command))
endef
ifneq ($(_ms.$u.static),)
$(eval $(call _ms_product,static,$(_archived)))
endif
ifneq ($(_ms.$u.shared),)
$(eval $(call _ms_product,shared,$(_pic_objects) $(_libraries)))
endif
ifneq ($(_ms.$u.exe),)
$(eval $(call _ms_product,exe,$(_objects) $(_libraries)))
endif
ifneq ($(PACKAGES),)
.PHONY: $u
$u: $(_ms.$u.products) $(_ms.$u.requires)
endif
