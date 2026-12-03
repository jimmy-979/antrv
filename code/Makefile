# ============================================================
# RISC-V Embedded Software Makefile
# ============================================================

# ---------------------------- Toolchain ------------------------------- #

CROSS_COMPILE ?= riscv32-unknown-elf-

CC      := $(CROSS_COMPILE)gcc
OBJCOPY := $(CROSS_COMPILE)objcopy
OBJDUMP := $(CROSS_COMPILE)objdump
SIZE    := $(CROSS_COMPILE)size

# ---------------------------- Configuration --------------------------- #

BUILD         ?= build
LINKER_SCRIPT ?= link.ld

ARCH ?= rv32i
ABI  ?= ilp32

# ---------------------------- Common Makefile -------------------------- #

CALLER_MAKEFILE := $(abspath $(lastword $(MAKEFILE_LIST)))
CALLER_DIR := $(patsubst %/,%,$(dir $(CALLER_MAKEFILE)))
include ../common.mk

# ---------------------------- Directories ----------------------------- #

DRIVER_DIR     := drivers
TEST_DIR       := tests
COMMON_DIR     := tests/common
HAL_INCLUDE_DIR ?= ../hal/build/c-header

# ---------------------------- Compiler flags -------------------------- #

ARCH_FLAGS := -march=$(ARCH) -mabi=$(ABI) -mcmodel=medany

CFLAGS ?= -O2 -g
CFLAGS += $(ARCH_FLAGS)
CFLAGS += -ffunction-sections -fdata-sections
CFLAGS += -Wall -Wextra

CPPFLAGS += -I$(DRIVER_DIR)
CPPFLAGS += -I$(COMMON_DIR)
CPPFLAGS += -I$(HAL_INCLUDE_DIR)

ASFLAGS += $(ARCH_FLAGS)

# ---------------------------- Linker flags ----------------------------- #

LDFLAGS += $(ARCH_FLAGS)
LDFLAGS += -nostartfiles
LDFLAGS += -T$(LINKER_SCRIPT)
LDFLAGS += -Wl,--gc-sections
LDFLAGS += -Wl,--build-id=none

LDLIBS += -lc -lm -lgcc

# ---------------------------- Test flags ------------------------------- #

DHRY_CFLAGS ?= -O3 -DTIME

# ============================================================
# Source discovery
# ============================================================

# Automatically discover top-level C and assembly tests.
TEST_C_SRCS := $(wildcard $(TEST_DIR)/*.c)
TEST_S_SRCS := $(wildcard $(TEST_DIR)/*.S)

# Dhrystone consists of multiple C source files.
DHRY_SRCS := $(wildcard $(TEST_DIR)/dhry/*.c)

# Common source files linked into every executable.
COMMON_SRCS := \
	startup.S \
	syscalls.c \
	$(wildcard $(DRIVER_DIR)/*.c)

# ============================================================
# Object files
# ============================================================

COMMON_OBJS := \
	$(patsubst %.c,$(BUILD)/%.o,$(filter %.c,$(COMMON_SRCS))) \
	$(patsubst %.S,$(BUILD)/%.o,$(filter %.S,$(COMMON_SRCS)))

DHRY_OBJS := $(patsubst %.c,$(BUILD)/%.o,$(DHRY_SRCS))

# ============================================================
# Executable discovery
# ============================================================

# One ELF for each top-level test source.
TEST_ELFS := \
	$(patsubst $(TEST_DIR)/%.c,$(BUILD)/%.elf,$(TEST_C_SRCS)) \
	$(patsubst $(TEST_DIR)/%.S,$(BUILD)/%.elf,$(TEST_S_SRCS))
ASM_TEST_ELFS := $(patsubst $(TEST_DIR)/%.S,$(BUILD)/%.elf,$(TEST_S_SRCS))

# One ELF for all Dhrystone source files.
DHRY_ELF := $(BUILD)/dhry.elf

ELFS := $(TEST_ELFS) $(DHRY_ELF)

# All individual test names, including Dhrystone.
TEST_NAMES := $(basename $(notdir $(TEST_ELFS))) dhry

# ============================================================
# Default target
# ============================================================

.DEFAULT_GOAL := all

.PHONY: all
all: $(ELFS)
	$(call INFO,Build completed)
	@$(SIZE) $(ELFS)

# ============================================================
# Compilation rules
# ============================================================

# C sources
$(BUILD)/%.o: %.c $(HAL_OUTPUTS)
	$(call INFO,Compiling $<)
	@mkdir -p $(dir $@)
	@$(CC) $(CPPFLAGS) $(CFLAGS) -MMD -MP -c $< -o $@

# Assembly sources
$(BUILD)/%.o: %.S
	$(call INFO,Assembling $<)
	@mkdir -p $(dir $@)
	@$(CC) $(CPPFLAGS) $(ASFLAGS) -MMD -MP -c $< -o $@

# Dhrystone sources
$(BUILD)/$(TEST_DIR)/dhry/%.o: $(TEST_DIR)/dhry/%.c
	$(call INFO,Compiling Dhrystone source $<)
	@mkdir -p $(dir $@)
	@$(CC) $(CPPFLAGS) $(ARCH_FLAGS) $(DHRY_CFLAGS) \
		-ffunction-sections -fdata-sections \
		-MMD -MP -c $< -o $@

# ============================================================
# Linking rules
# ============================================================

# Generic test executable.
# Example: build/uart_test.elf
#          build/gpio_c_test.elf
$(BUILD)/%.elf: $(BUILD)/$(TEST_DIR)/%.o $(COMMON_OBJS)
	$(call INFO,Linking $@)
	@mkdir -p $(dir $@)
	@$(CC) $(LDFLAGS) \
		-Wl,-Map,$(@:.elf=.map) \
		-o $@ $^ $(LDLIBS)

# Assembly tests define their own entry point and don't use the C startup.
$(ASM_TEST_ELFS): $(BUILD)/%.elf: $(BUILD)/$(TEST_DIR)/%.o
	$(call INFO,Linking assembly test $@)
	@mkdir -p $(dir $@)
	@$(CC) $(LDFLAGS) \
		-Wl,-Map,$(@:.elf=.map) \
		-o $@ $< $(LDLIBS)

# Dhrystone executable
$(DHRY_ELF): $(DHRY_OBJS) $(COMMON_OBJS)
	$(call INFO,Linking Dhrystone)
	@mkdir -p $(dir $@)
	@$(CC) $(LDFLAGS) \
		-Wl,-Map,$(@:.elf=.map) \
		-o $@ $^ $(LDLIBS)

# ============================================================
# Individual test targets
# ============================================================

.PHONY: $(TEST_NAMES)

$(TEST_NAMES): %: $(BUILD)/%.elf

# ============================================================
# HEX generation
# ============================================================

HEX_FILES := $(ELFS:.elf=.hex)

.PHONY: hex
hex: $(HEX_FILES)
	$(call INFO,HEX generation completed)

$(BUILD)/%.hex: $(BUILD)/%.elf
	$(call INFO,Generating HEX $@)
	$(OBJCOPY) -O verilog $< $@

# ============================================================
# Disassembly
# ============================================================

DIS_FILES := $(ELFS:.elf=.dis)

.PHONY: disasm
disasm: $(DIS_FILES)
	$(call INFO,Disassembly generation completed)

$(BUILD)/%.dis: $(BUILD)/%.elf
	$(call INFO,Generating disassembly $@)
	$(OBJDUMP) -d -S $< > $@

# ============================================================
# Clean
# ============================================================

.PHONY: clean
clean:
	$(call INFO,Cleaning build directory)
	@rm -rf $(BUILD)

# ============================================================
# Help
# ============================================================

.PHONY: help
help:
	$(call INFO,RISC-V Embedded Software Build)
	@printf '\nTargets:\n'
	@printf '  all       Build all tests\n'
	@printf '  hex       Generate HEX files\n'
	@printf '  disasm    Generate disassembly files\n'
	@printf '  clean     Remove build directory\n'
	@printf '  help      Show this message\n'
	@printf '\nDiscovered tests:\n'
	@$(foreach test,$(TEST_NAMES),printf '  $(test)\n';)
	@printf '\nConfiguration:\n'
	@printf '  CROSS_COMPILE=$(CROSS_COMPILE)\n'
	@printf '  ARCH=$(ARCH)\n'
	@printf '  ABI=$(ABI)\n'
	@printf '  LINKER_SCRIPT=$(LINKER_SCRIPT)\n'
	@printf '  BUILD=$(BUILD)\n'
	@printf '  HAL_INCLUDE_DIR=$(HAL_INCLUDE_DIR)\n'

# ============================================================
# Dependency files
# ============================================================

DEPS := $(shell find $(BUILD) -name '*.d' 2>/dev/null)
-include $(DEPS)