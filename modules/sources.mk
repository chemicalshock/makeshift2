# --------------------------------------------------------------------
# !\file sources.mk
# !\brief Discover the sources and product types of unit $u.
# Copyright (c) 2026. Colin J.D. Stewart. All rights reserved
# --------------------------------------------------------------------
_root := $(_ms.$u.dir)
_src := $(_root)$(_ms.$u.SRC_DIR)
_inc := $(_root)$(or $(_ms.$u.INC_DIR),$(_ms.$u.SRC_DIR)/inc)
_out := $(_ms.$u.out)
$(call _ms_validate,path,$(_src))
$(call _ms_validate,path,$(_inc))
_files := $(sort $(patsubst $(_root)%,%,$(shell $(_ms_helper) sources $(_src))))
ifneq ($(filter INVALID,$(_files)),)
$(error Unsupported source path in $(_src). Use simple file names without spaces or Make metacharacters)
endif
_files := $(filter-out $(_ms.$u.EXCLUDE),$(_files))
_lib := $(patsubst $(_ms.$u.SRC_DIR)/%,%,$(filter $(_ms.$u.SRC_DIR)/lib/%,$(_files)))
_bin := $(patsubst $(_ms.$u.SRC_DIR)/%,%,$(filter $(_ms.$u.SRC_DIR)/bin/%,$(_files)))
_exe := $(_ms.$u.BUILD_EXE)
_static := $(_ms.$u.BUILD_STATIC)
_shared := $(_ms.$u.BUILD_SHARED)
ifneq ($(strip $(filter-out 0 1,$(_exe) $(_static) $(_shared)) $(foreach setting,_exe _static _shared,$(word 2,$($(setting))))),)
$(error $u: BUILD_EXE, BUILD_STATIC and BUILD_SHARED must be 0 or 1)
endif
ifeq ($(strip $(_exe)$(_static)$(_shared)),)
_exe := $(if $(_bin),1)
_static := $(if $(_bin),,$(if $(_lib),1))
endif
_ms.$u.src := $(_src)
_ms.$u.inc := $(_inc)
_ms.$u.lib := $(_lib)
_ms.$u.bin := $(_bin)
_ms.$u.static := $(if $(filter 1,$(_static)),$(_out)/lib/lib$u.a)
_ms.$u.shared := $(if $(filter 1,$(_shared)),$(_out)/lib/lib$u$(_ms_shared_ext))
_ms.$u.exe := $(if $(filter 1,$(_exe)),$(_out)/bin/$u$(_ms_exe_ext))
_ms.$u.products := $(strip $(_ms.$u.static) $(_ms.$u.shared) $(_ms.$u.exe))
