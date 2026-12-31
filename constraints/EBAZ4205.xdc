# EBAZ4205 Zynq-7010 (XC7Z010 CLG400) constraints
# Board pin mappings derived from the included EBAZ4205 schematic and board XDC.

# 33.333 MHz oscillator on X5.
create_clock -period 30.000 -name i_Clk [get_ports i_Clk]
set_property -dict {PACKAGE_PIN N18 IOSTANDARD LVCMOS33} [get_ports i_Clk]

# On-board red and green LEDs.
set_property -dict {PACKAGE_PIN W14 IOSTANDARD LVCMOS33} [get_ports o_LED_1]
set_property -dict {PACKAGE_PIN W13 IOSTANDARD LVCMOS33} [get_ports o_LED_2]

# Auxiliary LED pins where available on the EBAZ4205 board layout.
set_property -dict {PACKAGE_PIN H18 IOSTANDARD LVCMOS33} [get_ports o_LED_3]
set_property -dict {PACKAGE_PIN E19 IOSTANDARD LVCMOS33} [get_ports o_LED_4]

# On-board switches.
set_property -dict {PACKAGE_PIN G20 IOSTANDARD LVCMOS33} [get_ports i_Switch_1]
set_property -dict {PACKAGE_PIN J18 IOSTANDARD LVCMOS33} [get_ports i_Switch_2]

# Auxiliary J3/J5 header pins used as the remaining switch inputs.
set_property -dict {PACKAGE_PIN V13 IOSTANDARD LVCMOS33} [get_ports i_Switch_3]
set_property -dict {PACKAGE_PIN U12 IOSTANDARD LVCMOS33} [get_ports i_Switch_4]

# Serial debug header.
set_property -dict {PACKAGE_PIN H16 IOSTANDARD LVCMOS33} [get_ports i_UART_RX]
set_property -dict {PACKAGE_PIN H17 IOSTANDARD LVCMOS33} [get_ports o_UART_TX]
