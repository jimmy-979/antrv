# ------------------------------ Configuration ------------------------------ #
DESIGN ?= ../manifest/antrv_fpga.toml
ELF ?=

SDC ?= ../constraints/Go_Board_Clock_Constraint.sdc
PCF ?= ../constraints/Go_Board_Pin_Constraints.pcf

BUILD ?= build

YOSYS_SYNTH_FLAGS ?= -noflatten
# --------------------------------------------------------------------------- #

TOP := $(shell python3 ../python/parse_design.py $(DESIGN) --field top)
SOURCES := $(shell python3 ../python/parse_design.py $(DESIGN) --field sources --root ..)

# Build artifacts
JSON := $(BUILD)/synth/$(TOP).json
ASC := $(BUILD)/pnr/$(TOP).asc
BIN := $(BUILD)/bitstream/$(TOP).bin

include ../common.mk
.PHONY: all synth pnr bits clean

# -------------------------------- Synthesis -------------------------------- #
synth: $(JSON)
$(JSON):
	@mkdir -p $(BUILD)/synth
	@yosys -p  "read_slang --top $(TOP) $(SOURCES); \
				synth_ice40 -top $(TOP) $(YOSYS_SYNTH_FLAGS); \
				write_json $@" > $(BUILD)/synth/$(TOP).synth.log 2>&1; \
	status=$$?; \
	if [ $$status -ne 0 ]; then \
		$(call ERROR,Yosys synthesis failed (exit code $$status)); \
		exit $$status; \
	fi; \
	python3 ../python/yosys_stats.py \
		$(BUILD)/synth/$(TOP).synth.log \
		$(BUILD)/synth/$(TOP).synth.stats || \
		$(call ERROR,Yosys statistics parsing failed)
# --------------------------------------------------------------------------- #

# ----------------------------------- PnR ----------------------------------- #
pnr: $(ASC)
$(ASC): $(JSON)
	@mkdir -p $(BUILD)/pnr
	@nextpnr-ice40  --json $(JSON) \
					--top $(TOP) \
					--sdc $(SDC) \
					--sdf $(BUILD)/pnr/$(TOP).sdf \
					--hx1k \
					--package vq100 \
					--pcf $(PCF) \
					--asc $(ASC) > $(BUILD)/pnr/$(TOP).pnr.log 2>&1; \
	status=$$?; \
	if [ $$status -ne 0 ]; then \
		$(call ERROR,nextpnr failed (exit code $$status)); \
		exit $$status; \
	fi; \
	python3 ../python/nextpnr_stats.py \
		$(BUILD)/pnr/$(TOP).pnr.log \
		$(BUILD)/pnr/$(TOP).pnr.stats || \
		$(call ERROR,nextpnr statistics parsing failed)
# --------------------------------------------------------------------------- #

# -------------------------------- Bitstream -------------------------------- #
bits: $(BIN)
$(BIN): $(ASC)
	@mkdir -p $(BUILD)/bitstream
	@icepack $(ASC) $@
# --------------------------------------------------------------------------- #

# ---------------------------------- Clean ---------------------------------- #
clean:
	@rm -rf $(BUILD)
# --------------------------------------------------------------------------- #
