# -------------------------------------------------- Configuration --------------------------------------------------- #
FPGA ?= ice40
DESIGN ?= ../manifest/antrv_fpga.toml
ELF ?=

BUILD ?= build
FPGA_ROM_SIZE_BYTES ?= 1024
FPGA_RAM_SIZE_BYTES ?= 1024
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

.DEFAULT_GOAL := all
CALLER_DIR := $(CURDIR)
include ../common.mk
.PHONY: all synth pnr bits clean

ifeq ($(FPGA),ice40)
include Makefile.ice40
else ifeq ($(FPGA),zynq)
include Makefile.zynq
else
$(error Unsupported FPGA '$(FPGA)'; choose FPGA=ice40 or FPGA=zynq)
endif

all: bits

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
	@rm -rf $(BUILD) .Xil vivado_featurestore.json clockInfo.txt
# -------------------------------------------------------------------------------------------------------------------- #
