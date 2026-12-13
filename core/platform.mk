# --------------------------------------------------------------------
# !\file platform.mk
# !\brief Target flags and product naming conventions.
# Copyright (c) 2026. Colin J.D. Stewart. All rights reserved
# --------------------------------------------------------------------
_ms_windows_cross := $(and $(filter windows,$(TARGET_PLATFORM)),$(filter-out windows,$(_ms_platform)))
ifneq ($(_ms_windows_cross),)
ifneq ($(filter test,$(MAKECMDGOALS)),)
$(error Run Windows tests on Windows)
endif
else
ifneq ($(TARGET_ARCH),$(_ms_machine))
ifneq ($(filter x86_64 i386 i486 i586 i686,$(_ms_machine)),)
_ms_arch_flags := $(if $(filter i386 i486 i586 i686 x86,$(TARGET_ARCH)),-m32,$(if $(filter x86_64,$(TARGET_ARCH)),-m64))
endif
endif
endif
_ms_exe_ext := $(if $(filter windows,$(TARGET_PLATFORM)),.exe)
_ms_shared_ext := $(if $(filter darwin,$(TARGET_PLATFORM)),.dylib,$(if $(filter windows,$(TARGET_PLATFORM)),.dll,.so))
_ms_pic := $(if $(filter-out windows,$(TARGET_PLATFORM)),-fPIC)
_ms_shared := $(if $(filter darwin,$(TARGET_PLATFORM)),-dynamiclib,-shared)

ifeq ($(TARGET_PLATFORM),linux)
_ms_soname = -Wl,-soname,$(notdir $1)
_ms_loader := $$ORIGIN
else ifeq ($(TARGET_PLATFORM),darwin)
_ms_soname = -Wl,-install_name,@rpath/$(notdir $1)
_ms_loader := @loader_path
endif

ifneq ($(_ms_loader),)
_ms_runpath = -Wl,-rpath,'$(_ms_loader)/../../$1/lib'
_ms_installed_path = -Wl,-rpath,'$(_ms_loader)/../lib'
_ms_test_path = -Wl,-rpath,$(call _ms_quote,$(CURDIR)/$(_ms.$1.out)/lib)
endif
