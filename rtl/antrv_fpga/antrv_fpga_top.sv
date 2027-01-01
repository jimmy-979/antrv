module antrv_fpga_top #(
    parameter bit ENA_ZICSR = 1'b1,
    parameter bit ENA_M     = 1'b1,
    parameter bit ENA_F     = 1'b1
) (
    input  logic clk_i,
    inout  wire  led_1_io,
    inout  wire  led_2_io,
    inout  wire  led_3_io,
    inout  wire  led_4_io,
    inout  wire  switch_1_io,
    inout  wire  switch_2_io,
    inout  wire  switch_3_io,
    inout  wire  switch_4_io,
    input  logic uart_rx_i,
    output logic uart_tx_o,
    output logic segment1_a_o,
    output logic segment1_b_o,
    output logic segment1_c_o,
    output logic segment1_d_o,
    output logic segment1_e_o,
    output logic segment1_f_o,
    output logic segment1_g_o,
    output logic segment2_a_o,
    output logic segment2_b_o,
    output logic segment2_c_o,
    output logic segment2_d_o,
    output logic segment2_e_o,
    output logic segment2_f_o,
    output logic segment2_g_o,
    output logic vga_hsync_o,
    output logic vga_vsync_o,
    output logic vga_red_0_o,
    output logic vga_red_1_o,
    output logic vga_red_2_o,
    output logic vga_grn_0_o,
    output logic vga_grn_1_o,
    output logic vga_grn_2_o,
    output logic vga_blu_0_o,
    output logic vga_blu_1_o,
    output logic vga_blu_2_o,
    inout  wire  pmod_1_io,
    inout  wire  pmod_2_io,
    inout  wire  pmod_3_io,
    inout  wire  pmod_4_io,
    inout  wire  pmod_7_io,
    inout  wire  pmod_8_io,
    inout  wire  pmod_9_io,
    inout  wire  pmod_10_io
);

  assign {segment1_a_o, segment1_b_o, segment1_c_o, segment1_d_o,
        segment1_e_o, segment1_f_o, segment1_g_o, segment2_a_o,
        segment2_b_o, segment2_c_o, segment2_d_o, segment2_e_o,
        segment2_f_o, segment2_g_o} = {14{1'bz}};

  assign {vga_hsync_o, vga_vsync_o, vga_red_0_o, vga_red_1_o,
        vga_red_2_o, vga_grn_0_o, vga_grn_1_o, vga_grn_2_o,
        vga_blu_0_o, vga_blu_1_o, vga_blu_2_o} = {11{1'bz}};

  assign {pmod_1_io, pmod_2_io, pmod_3_io, pmod_4_io,
        pmod_7_io, pmod_8_io, pmod_9_io, pmod_10_io} = {8{1'bz}};

  antrv_top #(
      .ROM_ADDR_WIDTH($clog2('h400 / 4)),
      .RAM_ADDR_WIDTH($clog2('h400 / 4)),
      .ENA_ZICSR     (ENA_ZICSR),
      .ENA_M         (ENA_M),
      .ENA_F         (ENA_F),
      .GPIO_WIDTH    (8)
  ) inst_antrv_top (
      .clk_i(clk_i),
      .rst_n_i(1'b1),
      .gpio_pins_io({
        led_4_io, led_3_io, led_2_io, led_1_io, switch_4_io, switch_3_io, switch_2_io, switch_1_io
      }),
      .uart_rx_i(uart_rx_i),
      .uart_tx_o(uart_tx_o)
  );

endmodule
