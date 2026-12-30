# =============================================================================
# SystemRDL Generation Makefile
# =============================================================================

RDL   ?= antrv.rdl
BUILD ?= build

CALLER_MAKEFILE := $(abspath $(lastword $(MAKEFILE_LIST)))
CALLER_DIR := $(patsubst %/,%,$(dir $(CALLER_MAKEFILE)))

include ../common.mk

.DEFAULT_GOAL := all

.PHONY: all verilog c-header html clean

all: verilog c-header html

# =============================================================================
# SystemVerilog Generation
# =============================================================================

verilog:
	$(call INFO,Generating SystemVerilog from $(RDL))
	@mkdir -p "$(BUILD)/regblock"
	@peakrdl regblock "$(RDL)"  \
		-o "$(BUILD)/regblock/" \
		--default-reset arst_n  \
		> "$(BUILD)/verilog.log" 2>&1

	@{ \
		printf '%s\n' '`verilator_config'; \
		for source in "$(BUILD)/regblock/"*.sv; do \
			case "$$source" in \
				*_pkg.sv) \
					printf 'lint_off -rule UNUSEDPARAM -file "*%s"\n' \
						"$$(basename "$$source")" ;; \
				*) \
					printf 'lint_off -rule MULTIDRIVEN -file "*%s"\n' \
						"$$(basename "$$source")"; \
					printf 'lint_off -rule UNUSEDSIGNAL -file "*%s"\n' \
						"$$(basename "$$source")" ;; \
			esac; \
		done; \
		printf '%s\n' 'lint_off -rule UNUSEDSIGNAL -file "*apb3_intf.sv"'; \
	} > "$(BUILD)/regblock/verilator.vlt"

# =============================================================================
# C Header Generation
# =============================================================================

c-header:
	$(call INFO,Generating C header from $(RDL))
	@mkdir -p "$(BUILD)/c-header"
	@peakrdl c-header "$(RDL)" -o "$(BUILD)/c-header/$(basename $(notdir $(RDL))).h" > "$(BUILD)/c-header.log" 2>&1
	@sed -i 's/__attribute__ ((__packed__))//g' "$(BUILD)/c-header/$(basename $(notdir $(RDL))).h"

# =============================================================================
# HTML Documentation Generation
# =============================================================================

html:
	$(call INFO,Generating HTML documentation from $(RDL))
	@mkdir -p "$(BUILD)/html"
	@peakrdl html "$(RDL)" -o "$(BUILD)/html/" > "$(BUILD)/html.log" 2>&1
	$(call INFO,HTML documentation generated)

# =============================================================================
# Clean
# =============================================================================

clean:
	$(call INFO,Cleaning build directory: $(BUILD))
	@rm -rf $(BUILD)
