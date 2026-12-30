# ------------------------------------------------- Makefile logging ------------------------------------------------- #
CYAN  := \033[36m
RED   := \033[31m
RESET := \033[0m

INFO  = @printf '$(CYAN)[$(notdir $(CALLER_DIR))]$(RESET) %s\n' "$(1)"
ERROR = printf '$(RED)[$(notdir $(CALLER_DIR))]$(RESET) %s\n' "$(1)" >&2
# -------------------------------------------------------------------------------------------------------------------- #

# -------------------------------------------------- Common targets -------------------------------------------------- #
.PHONY: hal firmware cleanall

RDLS := ../hal/gpio.rdl \
				../hal/uart.rdl

HAL_OUTPUTS :=  ../hal/build/regblock/gpio_reg_file_pkg.sv \
								../hal/build/regblock/gpio_reg_file.sv     \
								../hal/build/regblock/uart_reg_file_pkg.sv \
								../hal/build/regblock/uart_reg_file.sv     \
								../hal/build/regblock/verilator.vlt        \
								../hal/build/c-header/gpio.h               \
								../hal/build/c-header/uart.h

hal: $(HAL_OUTPUTS)
$(HAL_OUTPUTS) &: $(RDLS)
	@for rdl in $(notdir $(RDLS)); do                 \
		$(MAKE) --no-print-directory --silent -C ../hal RDL=$$rdl verilog c-header || exit $$?; \
	done

firmware:
	@$(MAKE) --no-print-directory --silent -C ../code all

cleanall: clean
	@$(MAKE) --no-print-directory --silent -C ../hal clean
	@$(MAKE) --no-print-directory --silent -C ../code clean
# -------------------------------------------------------------------------------------------------------------------- #
