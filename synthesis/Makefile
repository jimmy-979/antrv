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


# CODE_LINKER_SCRIPT ?= fpga_link.ld

# ifneq ($(strip $(ELF)),)
# CODE_BUILD_DIR := $(patsubst %/,%,$(dir $(abspath $(ELF))))
# CODE_FIRMWARE_TARGET := $(abspath $(ELF))
# else
# .PHONY: require-firmware-elf
# firmware: require-firmware-elf

# require-firmware-elf:
# 	@echo "Set ELF=path/to/program.elf to build the selected firmware with $(CODE_LINKER_SCRIPT)." >&2
# 	@exit 1
# endif

# # Synthesis configuration





# FIRMWARE_CONFIG := $(BUILD)/$(TOP).firmware.config
# SYNTH_CONFIG := $(BUILD)/synth/$(TOP).synth.config

# # Firmware initialization
# ifneq ($(strip $(ELF)),)
# ROM_HEX := $(BUILD)/$(TOP).rom.hex
# RAM_HEX := $(BUILD)/$(TOP).ram.hex

# HEX_FILES := $(ROM_HEX) $(RAM_HEX)



# .DEFAULT_GOAL := help

# include ../common.mk

# .PHONY: all firmware synth pnr bits hex clean cleanall help FORCE

# # --------------------------------------------------------------
# # Main targets
# # --------------------------------------------------------------

# all: hal firmware
# 	@$(MAKE) bits

# hex: $(HEX_FILES)
# 	@test -n "$(ELF)" || { \
# 		echo "Set ELF=path/to/program.elf to generate memory hex files." >&2; \
# 		exit 1; \
# 	}

# # --------------------------------------------------------------
# # Firmware configuration
# # --------------------------------------------------------------

# $(FIRMWARE_CONFIG): FORCE
# 	@mkdir -p $(BUILD)
# 	@printf '%s\n' '$(abspath $(ELF))' > "$@.tmp"
# 	@cmp -s "$@.tmp" "$@" || mv "$@.tmp" "$@"
# 	@rm -f "$@.tmp"

# ifneq ($(strip $(ELF)),)

# $(HEX_FILES) &: $(ELF) ../python/elf_to_hex.py $(FIRMWARE_CONFIG) Makefile
# 	@mkdir -p $(BUILD)
# 	@python3 ../python/elf_to_hex.py "$(ELF)" \
# 		--rom "$(ROM_HEX)" \
# 		--ram "$(RAM_HEX)"

# endif

# # --------------------------------------------------------------
# # Synthesis configuration
# # --------------------------------------------------------------

# $(SYNTH_CONFIG): FORCE
# 	@mkdir -p $(BUILD)/synth
# 	@printf '%s\n' '$(YOSYS_SYNTH_FLAGS)' > "$@.tmp"
# 	@cmp -s "$@.tmp" "$@" || mv "$@.tmp" "$@"
# 	@rm -f "$@.tmp"

# # --------------------------------------------------------------
# # Synthesis
# # --------------------------------------------------------------



# # --------------------------------------------------------------
# # Place and route
# # --------------------------------------------------------------



# # --------------------------------------------------------------
# # Bitstream generation
# # --------------------------------------------------------------

# bits: $(BIN)
# $(BIN): $(ASC)
# 	@mkdir -p $(BUILD)/bitstream
# 	@icepack $(ASC) $@

# # --------------------------------------------------------------
# # Cleanup
# # --------------------------------------------------------------

# clean:
# 	@rm -rf $(BUILD)
