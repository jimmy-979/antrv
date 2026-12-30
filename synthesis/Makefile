# -------------------------------------------------- Configuration --------------------------------------------------- #
DESIGN ?= ../manifest/antrv_fpga.toml
ELF ?=

SDC ?= ../constraints/Go_Board_Clock_Constraint.sdc
PCF ?= ../constraints/Go_Board_Pin_Constraints.pcf

BUILD ?= build
FPGA_ROM_SIZE_BYTES ?= 1024
FPGA_RAM_SIZE_BYTES ?= 1024

YOSYS_SYNTH_FLAGS ?=
# -------------------------------------------------------------------------------------------------------------------- #

TOP := $(shell python3 ../python/parse_design.py $(DESIGN) --field top)
ifneq ($(.SHELLSTATUS),0)
    $(error Failed to parse design top from '$(DESIGN)')
endif

SOURCES := $(shell python3 ../python/parse_design.py $(DESIGN) --field sources --root ..)
ifneq ($(.SHELLSTATUS),0)
    $(error Failed to parse design sources from '$(DESIGN)')
endif

ifneq ($(strip $(ELF)),)
    ELF_TAG := $(subst /,_,$(ELF))
    ROM_INIT := $(BUILD)/meminit/$(ELF_TAG).rom.hex
    RAM_INIT := $(BUILD)/meminit/$(ELF_TAG).ram.hex
    MEM_INIT_FILES := $(ROM_INIT) $(RAM_INIT)
    SLANG_DEFINES := -DANTRV_ROM_INIT_FILE="$(abspath $(ROM_INIT))" \
                     -DANTRV_RAM_INIT_FILE="$(abspath $(RAM_INIT))"
else
    MEM_INIT_FILES :=
    SLANG_DEFINES :=
endif

# Build artifacts
JSON := $(BUILD)/synth/$(TOP).json
ASC := $(BUILD)/pnr/$(TOP).asc
BIN := $(BUILD)/bitstream/$(TOP).bin

.DEFAULT_GOAL := all
CALLER_DIR := $(CURDIR)
include ../common.mk
.PHONY: all synth pnr bits clean

all: bits

# ---------------------------------------------------- Synthesis ----------------------------------------------------- #
synth: $(JSON)
$(JSON): $(DESIGN) $(wildcard ../manifest/*.toml) $(SOURCES) $(HAL_OUTPUTS) $(MEM_INIT_FILES)
	@mkdir -p $(BUILD)/synth
	@yosys -p "$$(printf '%s\n' \
		'read_slang $(SLANG_DEFINES) --top $(TOP) $(SOURCES);' \
		'synth_ice40 -top $(TOP) $(YOSYS_SYNTH_FLAGS);' \
		'write_json $@')" > $(BUILD)/synth/$(TOP).synth.log 2>&1; \
	status=$$?; \
	if [ $$status -ne 0 ]; then \
		$(call ERROR,Yosys synthesis failed (exit code $$status)); \
		exit $$status; \
	fi; \
	python3 ../python/yosys_stats.py \
		$(BUILD)/synth/$(TOP).synth.log \
		$(BUILD)/synth/$(TOP).synth.stats || \
		{ $(call ERROR,Yosys statistics parsing failed); exit 1; }
# -------------------------------------------------------------------------------------------------------------------- #

# ------------------------------------------------------- PnR -------------------------------------------------------- #
pnr: $(ASC)
$(ASC): $(JSON) $(SDC) $(PCF)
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
	stats_status=0; \
	python3 ../python/nextpnr_stats.py \
		$(BUILD)/pnr/$(TOP).pnr.log \
		$(BUILD)/pnr/$(TOP).pnr.stats || stats_status=$$?; \
	if [ $$stats_status -ne 0 ]; then \
		$(call ERROR,nextpnr statistics parsing failed); \
	fi; \
	if [ $$status -ne 0 ]; then \
		$(call ERROR,nextpnr failed (exit code $$status)); \
		exit $$status; \
	fi; \
	if [ $$stats_status -ne 0 ]; then \
		exit $$stats_status; \
	fi
# -------------------------------------------------------------------------------------------------------------------- #

# ---------------------------------------------------- Bitstream ----------------------------------------------------- #
bits: $(BIN)
$(BIN): $(ASC)
	@mkdir -p $(BUILD)/bitstream
	@icepack $(ASC) $@
# -------------------------------------------------------------------------------------------------------------------- #

# ------------------------------------------------- ELF memory init -------------------------------------------------- #
ifneq ($(strip $(ELF)),)
$(ROM_INIT) $(RAM_INIT) &: $(ELF) ../python/elf_to_hex.py
	@mkdir -p $(BUILD)/meminit
	@python3 ../python/elf_to_hex.py $(ELF) --rom $(ROM_INIT) --ram $(RAM_INIT) \
		--rom-size $(FPGA_ROM_SIZE_BYTES) --ram-size $(FPGA_RAM_SIZE_BYTES)
endif
# -------------------------------------------------------------------------------------------------------------------- #

# ------------------------------------------------------ Clean ------------------------------------------------------- #
clean:
	$(call INFO,Cleaning build directory: $(BUILD))
	@rm -rf $(BUILD)
# -------------------------------------------------------------------------------------------------------------------- #
