# The simulator we want to run our tests with.
SIM := verilator

# The top-level language of the design (verilog or vhdl).
TOPLEVEL_LANG := verilog
DESIGN ?= ../manifest/tb_antrv.toml

# List of Verilog source files.
VERILOG_SOURCES := $(shell python3 ../python/parse_design.py $(DESIGN) --field sources --root ..)
ifneq ($(.SHELLSTATUS),0)
$(error Failed to parse design sources)
endif

# The name of the toplevel module/entity in your design.
COCOTB_TOPLEVEL := $(shell python3 ../python/parse_design.py $(DESIGN) --field top)
ifneq ($(.SHELLSTATUS),0)
$(error Failed to parse design top)
endif

# The Python modules which contain your testcases.
TESTS := firmware_test test_gpio test_uart test_hello_world
TEST ?= all

ifeq ($(TEST),all)
  SELECTED_TESTS := $(TESTS)
else ifneq ($(filter $(TEST),$(TESTS)),)
  SELECTED_TESTS := $(TEST)
else
  $(error Unknown TEST '$(TEST)'; choose all or one of: $(TESTS))
endif

empty :=
space := $(empty) $(empty)
comma := ,
COCOTB_TEST_MODULES := $(subst $(space),$(comma),$(addprefix simulation.tests.,$(SELECTED_TESTS)))

export PYTHONPATH := $(abspath ..):$(CURDIR)$(if $(PYTHONPATH),:$(PYTHONPATH))
COMPILE_ARGS += $(abspath ../hal/build/regblock/verilator.vlt)

# Set to 1 to enable waveform generation.
WAVES ?= 0
SIM_BUILD ?= build/waves-$(WAVES)
ifeq ($(WAVES),1)
  COMPILE_ARGS += --trace-fst --trace-structs
  SIM_ARGS += --trace --trace-file "$(TRACE_FILE)"
endif

ifeq ($(RUN_CASE),1)
# Includes cocotb's Makefiles which define the build and simulation flows for each supported simulator.
# This must be included *after* all of the variables above are defined.
include $(shell cocotb-config --makefiles)/Makefile.sim
else
.DEFAULT_GOAL := sim
CALLER_DIR := $(CURDIR)
include ../common.mk

ifneq ($(filter sim regression html,$(if $(MAKECMDGOALS),$(MAKECMDGOALS),sim)),)
ifneq ($(strip $(COCOTB_TEST_FILTER)),)
$(error COCOTB_TEST_FILTER is no longer supported; use an exact test case with make sim)
endif
endif

# Make parses a parameterized test name as a command-line variable assignment.
CASE_SELECTORS := $(foreach var,$(filter simulation.tests.%,$(.VARIABLES)),$(if $(filter command line,$(origin $(var))),$(var)))
ifneq ($(CASE_SELECTORS),)
ifneq ($(words $(CASE_SELECTORS)),1)
$(error Specify only one test case)
endif
ifneq ($(filter-out sim,$(MAKECMDGOALS)),)
$(error A test case can only be selected with make sim)
endif
export ANTRV_TEST_CASE := $(CASE_SELECTORS)=$($(CASE_SELECTORS))
endif

.PHONY: help sim regression html clean
export COCOTB_TEST_MODULES

help:
	@printf '%s\n' \
		'Simulation targets:' \
		'  sim         Run selected tests with full output (default).' \
		'  regression  Run selected tests with progress; use -j for parallel execution.' \
		'  html        Generate a test-status report.' \
		'  hal         Build HAL register files.' \
		'  firmware    Build HAL and firmware.' \
		'  clean       Remove the simulation build directory.' \
		'  cleanall    Also remove HAL and firmware builds.' \
		'  help        Show this message.' \
		'' \
		'Options:' \
		'  TEST=<name>       Select a test module (default: all).' \
		'                    Available: $(TESTS)' \
		'  WAVES=1           Enable waveform generation.' \
		'  SIM_BUILD=<path>  Set the simulation build directory.' \
		'  DESIGN=<path>     Set the design TOML configuration.' \
		'' \
		'Example: make sim simulation.tests.test_gpio.test_gpio/elf=gpio_c_test'

firmware: hal

cleanall: clean

sim: firmware
	+@python3 ../python/run_cocotb_tests.py --make "$(MAKE)" --build "$(SIM_BUILD)"

regression: firmware
	+@python3 ../python/regression_progress.py --make "$(MAKE)" --build "$(SIM_BUILD)"

html: firmware
	@python3 ../python/run_cocotb_tests.py --make "$(MAKE)" --build "$(SIM_BUILD)" --html "$(SIM_BUILD)/report.html"

clean:
	@rm -rf build
endif
