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
TESTS := test_firmware test_gpio test_uart test_hello_world
TEST ?= all

# For example, TEST=test_hello_world makes SELECTED_TESTS just test_hello_world.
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
# Cocotb imports this comma-separated module list; TEST selects one module or all by default.
# Example: TEST=test_hello_world yields `simulation.tests.test_hello_world`.
COCOTB_TEST_MODULES := $(subst $(space),$(comma),$(addprefix simulation.tests.,$(SELECTED_TESTS)))

export PYTHONPATH := $(abspath ..):$(CURDIR)$(if $(PYTHONPATH),:$(PYTHONPATH))
COMPILE_ARGS += $(abspath ../hal/build/regblock/verilator.vlt)

# Set to 1 to enable waveform generation.
WAVES ?= 0
ifeq ($(origin SIM_BUILD),undefined)
SIM_BUILD := build/waves-$(WAVES)
CLEAN_BUILD := build
else
CLEAN_BUILD := $(SIM_BUILD)
endif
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

# In wrapper mode, test selection must go through exact test-case arguments.
# Reject caller-supplied filters here; the Python runner sets COCOTB_TEST_FILTER
# only on its internal RUN_CASE=1 Make invocations for each individual test.
ifneq ($(filter sim regression html,$(if $(MAKECMDGOALS),$(MAKECMDGOALS),sim)),)
	ifneq ($(strip $(COCOTB_TEST_FILTER)),)
  $(error COCOTB_TEST_FILTER is no longer supported; use an exact test case with make sim)
	endif
endif

# Make parses a parameterized Cocotb test selector as a command-line variable.
# Collect those variables so the checks below can reject ambiguous selections.
# Example: `make sim simulation.tests.test_hello_world.test_hello_world/elf=hello_world`
# CASE_SELECTORS holds `simulation.tests.test_hello_world.test_hello_world/elf`.
CASE_SELECTORS := $(strip $(foreach var,\
	$(filter simulation.tests.%,$(.VARIABLES)),\
	$(if $(filter command line,$(origin $(var))),$(var))))
ifneq ($(CASE_SELECTORS),)
	ifneq ($(words $(CASE_SELECTORS)),1)
  $(error Specify only one test case)
	endif
	ifneq ($(filter-out sim,$(MAKECMDGOALS)),)
  $(error A test case can only be selected with make sim)
	endif
# Forward the exact selector to the Python runner, which filters discovered cases.
# It receives the selector together with its value, e.g.
# `simulation.tests.test_hello_world.test_hello_world/elf=hello_world`.
export COCOTB_SELECTED_TEST_CASE := $(CASE_SELECTORS)=$($(CASE_SELECTORS))
endif

.PHONY: help sim regression html clean
# The runner and Cocotb read this list from the environment.
export COCOTB_TEST_MODULES

help:
	@printf '%s\n' \
		'Simulation targets:' \
		'  sim         Run selected tests with full output (default).' \
		'  regression  Run selected tests with progress; use -j for parallel execution.' \
		'  html        Generate a test-status report.' \
		'  hal         Build HAL register files.' \
		'  firmware    Build HAL and firmware.' \
		'  clean       Remove build/, or SIM_BUILD if explicitly set.' \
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
		'Example: make sim simulation.tests.test_hello_world.test_hello_world/elf=hello_world'

firmware: hal

cleanall: clean

sim: firmware
	+@python3 ../python/run_cocotb_tests.py --make "$(MAKE)" --build "$(SIM_BUILD)"

regression: firmware
	+@python3 ../python/regression_progress.py --make "$(MAKE)" --build "$(SIM_BUILD)"

html: firmware
	@python3 ../python/run_cocotb_tests.py --make "$(MAKE)" --build "$(SIM_BUILD)" --html "$(SIM_BUILD)/report.html"

clean:
	$(call INFO,Cleaning build directory: $(CLEAN_BUILD))
	@rm -rf "$(CLEAN_BUILD)"
endif
