# --------------------------------------------------------------------
# !\file database.mk
# !\brief Record the same compiler commands used by the object recipes.
# Copyright (c) 2026. Colin J.D. Stewart. All rights reserved
# --------------------------------------------------------------------
_ms_compile_line = $(_ms_command) -MMD -MP -MF $1.d -MT $1 -c $2 -o $1
_ms_database := $(filter compdb compile_commands.json,$(MAKECMDGOALS))
ifneq ($(_ms_database),)
define _ms_record
$1: private _ms_command := $$(_ms.$u.$2)
$1: $(_work)/$3/%.o.json: $4/% _ms_force | $(_work)/.headers
	@mkdir -p $$(@D)
	@sh $$(call _ms_quote,$$(_ms_tools)/database.sh) record $$@ $$< $$(call _ms_quote,$$(call _ms_compile_line,$$(@:.json=),$$<))
compile_commands.json: $1
endef
.PHONY: compdb compile_commands.json
compdb: compile_commands.json
compile_commands.json:
	@sh $(call _ms_quote,$(_ms_tools)/database.sh) merge $@ $^
endif
