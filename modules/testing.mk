# --------------------------------------------------------------------
# !\file testing.mk
# !\brief Build native test programs and run the system test suite for each selected unit.
# Copyright (c) 2026. Colin J.D. Stewart. All rights reserved
# --------------------------------------------------------------------
_test_root := $(_ms.$u.dir)$(or $(_ms.$u.TEST_DIR),tst)
$(call _ms_validate,path,$(_test_root))
_test_files := $(sort $(shell $(_ms_helper) tests $(_test_root)))
ifneq ($(filter INVALID,$(_test_files)),)
$(error Unsupported test path in $(_test_root))
endif
_test_files := $(filter-out $(addprefix $(_ms.$u.dir),$(_ms.$u.TEST_EXCLUDE)),$(_test_files))
_ms.$u.test.c := $(_ms.$u.c) $(_ms.$u.TEST_CPPFLAGS)
_ms.$u.test.cpp := $(_ms.$u.cpp) $(_ms.$u.TEST_CPPFLAGS)
_test_objects := $(call _ms_objects,tests/obj,$(patsubst $(_test_root)/%,%,$(_test_files)))
$(foreach ext,c cpp,$(if $(filter %.$(ext).o,$(_test_objects)),$(eval $(call _ms_compile,$(filter %.$(ext).o,$(_test_objects)),test.$(ext),tests/obj,$(_test_root)))))
$(foreach obj,$(_test_objects),$(if $(wildcard $(obj).d),,$(eval $(obj): _ms_force)))
-include $(addsuffix .d,$(_test_objects))

define _ms_test
$2.inputs: private _ms_command := $$(_ms_test_command)
$2.inputs: _ms_force | _ms_prepare_$u
	@mkdir -p $$(@D)
	@$$(_ms_helper) signature $$@ $$(call _ms_quote,$$(_ms_command))
$2: private _ms_command := $$(_ms_test_command)
$2: $1 $(_archived) $(_libraries) $2.inputs
	$$(_ms_quiet)$$(_ms_command)
.PHONY: $2.run
$2.run: private _ms_args := $$(_ms.$u.TEST_ARGS)
$2.run: $2
	@printf '  Test     %s\n' '$2'
	@./$2 $$(_ms_args)
test: $2.run
endef
define _ms_register_test
$(eval _ms_binary := $(patsubst $(_work)/tests/obj/%.o,$(_work)/tests/bin/%.test$(_ms_exe_ext),$1))
$(eval _ms_test_command := $$(call _ms_driver,$(_lib) $(basename $1)) $$(_base_link_flags) $$(foreach d,$$(_dynamic),$$(call _ms_test_path,$$d)) -o $(_ms_binary) $1 $(_archived) $(_libraries) $$(_ms.$u.TEST_LDLIBS) $$(_libs))
$(eval $(call _ms_test,$1,$(_ms_binary)))
endef
$(foreach obj,$(_test_objects),$(call _ms_register_test,$(obj)))
_ms_tests := $(_ms_tests) $(_test_objects)

# One entry point owns the suite. Helper scripts stay private to the runner.
_runner := $(_test_root)/sy/runner
_runner := $(firstword $(wildcard $(_runner) $(if $(filter windows,$(_ms_platform)),$(_runner).exe)))
_runner := $(filter-out $(addprefix $(_ms.$u.dir),$(_ms.$u.TEST_EXCLUDE)),$(_runner))
ifneq ($(_runner),)
_system_test := $(_work)/tests/system.run
.PHONY: $(_system_test)
$(_system_test): private export MAKESHIFT_TEST_EXE := $(if $(_ms.$u.exe),$(CURDIR)/$(_ms.$u.exe))
$(_system_test): private _ms_args := $(_ms.$u.TEST_ARGS)
$(_system_test): $(_runner) $(_ms.$u.products) | _ms_prepare_$u
	@printf '  System   %s\n' '$<'
	@test -f '$<' && test -x '$<' || { echo "System test runner must be executable: $<" >&2; exit 1; }
	@./$< $(_ms_args)
test: $(_system_test)
_ms_tests := $(_ms_tests) $(_runner)
endif
