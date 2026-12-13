# --------------------------------------------------------------------
# !\file compiler.mk
# !\brief Compile unit $u with per-language flags and compiler depfiles.
# Copyright (c) 2026. Colin J.D. Stewart. All rights reserved
# --------------------------------------------------------------------
_work := $(_ms.$u.work)
_src := $(_ms.$u.src)
_lib := $(_ms.$u.lib)
_bin := $(_ms.$u.bin)
_needs := $(_ms.$u.deps)
ifneq ($(_ms.$u.exe),)
ifeq ($(_bin),)
$(error $u: BUILD_EXE needs an entry point under $(_src)/bin)
endif
endif
ifneq ($(_ms.$u.shared)$(_ms.$u.static),)
ifeq ($(_lib),)
$(error $u: a library needs sources under $(_src)/lib)
endif
endif
_ms_objects = $(addprefix $(_work)/$1/,$(addsuffix .o,$2))
_normal := $(if $(_ms.$u.static)$(_ms.$u.exe),$(_lib)) $(if $(_ms.$u.exe),$(_bin))
_ms_testing := $(and $(filter test,$(MAKECMDGOALS)),$(filter $u,$(_ms_selected)))
_objects := $(call _ms_objects,obj,$(sort $(_normal) $(if $(_ms_testing),$(_lib))))
_pic_objects := $(if $(_ms.$u.shared),$(call _ms_objects,pic,$(_lib)))
ifneq ($(filter %.c.o,$(_objects) $(_pic_objects)),)
$(call _ms_tool,$(_ms.$u.CC))
$(call _ms_check_target,$(_ms.$u.CC))
endif
ifneq ($(filter %.cpp.o,$(_objects) $(_pic_objects)),)
$(call _ms_tool,$(_ms.$u.CXX))
$(call _ms_check_target,$(_ms.$u.CXX))
endif
ifneq ($(_ms.$u.static),)
$(call _ms_tool,$(_ms.$u.AR))
endif
_includes := -I$(_ms.$u.inc) -I$(_work)/headers/internal -I$(_work)/headers/project -I$(_work)/headers/packages $(foreach d,$(_needs),-I$(_ms.$d.inc))
_public_flags := $(foreach d,$(_needs),$(_ms.$d.PUBLIC_CPPFLAGS))
_common := $(_ms_arch_flags) $(_ms_profile.$(MODE)) $(_includes) $(_public_flags) $(_ms.$u.PUBLIC_CPPFLAGS) $(_ms.$u.CPPFLAGS)
_ms.$u.c := $(_ms.$u.CC) -std=$(_ms.$u.C_STANDARD) $(_common) $(_ms.$u.CFLAGS)
_ms.$u.cpp := $(_ms.$u.CXX) -std=$(_ms.$u.STANDARD) $(_common) $(_ms.$u.CXXFLAGS)
_ms.$u.pic.c := $(_ms.$u.c) $(_ms_pic)
_ms.$u.pic.cpp := $(_ms.$u.cpp) $(_ms_pic)
ifneq ($(filter $u,$(_ms_pic_providers)),)
_ms.$u.c += $(_ms_pic)
_ms.$u.cpp += $(_ms_pic)
endif


.PHONY: _ms_prepare_$u
_ms_prepare_$u: private _ms_dirs := $(_work) $(_ms.$u.out)
_ms_prepare_$u: _ms_before
	@$(_ms_helper) prepare $(_ms_dirs)

$(_work)/.headers: private _ms_args := $(foreach d,$(_needs),$d $(_ms.$d.inc))
$(_work)/.headers: _ms_force | _ms_prepare_$u
	@sh $(call _ms_quote,$(_ms_tools)/includes.sh) prepare $(@D) $(_ms_args)

# Changing flags updates a signature only if the actual command changed.
define _ms_compile
$(_work)/.$2.flags: private _ms_command := $$(_ms.$u.$2)
$(_work)/.$2.flags: _ms_force | _ms_prepare_$u
	@$$(_ms_helper) signature $$@ $$(call _ms_quote,$$(_ms_command))
$1: private _ms_command := $$(_ms.$u.$2)
$1: $(_work)/$3/%.o: $(or $4,$(_src))/% $(_work)/.$2.flags $(_work)/.headers
	@mkdir -p $$(@D)
	$$(if $$(filter 1,$$(VERBOSE)),,@printf '  Compile  %s (%s)\n' '$$<' '$3')
	$$(_ms_quiet)$$(call _ms_compile_line,$$@,$$<)
$(if $(_ms_database),$(call _ms_record,$(addsuffix .json,$1),$2,$3,$(or $4,$(_src))))
endef
$(foreach ext,c cpp,$(if $(filter %.$(ext).o,$(_objects)),$(eval $(call _ms_compile,$(filter %.$(ext).o,$(_objects)),$(ext),obj))))
$(foreach ext,c cpp,$(if $(filter %.$(ext).o,$(_pic_objects)),$(eval $(call _ms_compile,$(filter %.$(ext).o,$(_pic_objects)),pic.$(ext),pic))))
# A missing dependency file invalidates its object even when the source is unchanged.
$(foreach obj,$(_objects) $(_pic_objects),$(if $(wildcard $(obj).d),,$(eval $(obj): _ms_force)))
-include $(addsuffix .d,$(_objects) $(_pic_objects))
