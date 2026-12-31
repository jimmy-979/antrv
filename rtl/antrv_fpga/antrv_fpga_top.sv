module antrv_fpga_top #(
    parameter bit ENA_ZICSR = 1'b1
) (
    input  logic i_Clk,
    inout  wire  o_LED_1,
    inout  wire  o_LED_2,
    inout  wire  o_LED_3,
    inout  wire  o_LED_4,
    inout  wire  i_Switch_1,
    inout  wire  i_Switch_2,
    inout  wire  i_Switch_3,
    inout  wire  i_Switch_4,
    input  logic i_UART_RX,
    output logic o_UART_TX,
    output wire  o_Segment1_A,
    output wire  o_Segment1_B,
    output wire  o_Segment1_C,
    output wire  o_Segment1_D,
    output wire  o_Segment1_E,
    output wire  o_Segment1_F,
    output wire  o_Segment1_G,
    output wire  o_Segment2_A,
    output wire  o_Segment2_B,
    output wire  o_Segment2_C,
    output wire  o_Segment2_D,
    output wire  o_Segment2_E,
    output wire  o_Segment2_F,
    output wire  o_Segment2_G,
    output wire  o_VGA_HSync,
    output wire  o_VGA_VSync,
    output wire  o_VGA_Red_0,
    output wire  o_VGA_Red_1,
    output wire  o_VGA_Red_2,
    output wire  o_VGA_Grn_0,
    output wire  o_VGA_Grn_1,
    output wire  o_VGA_Grn_2,
    output wire  o_VGA_Blu_0,
    output wire  o_VGA_Blu_1,
    output wire  o_VGA_Blu_2,
    inout  wire  io_PMOD_1,
    inout  wire  io_PMOD_2,
    inout  wire  io_PMOD_3,
    inout  wire  io_PMOD_4,
    inout  wire  io_PMOD_7,
    inout  wire  io_PMOD_8,
    inout  wire  io_PMOD_9,
    inout  wire  io_PMOD_10
);

  assign {o_Segment1_A, o_Segment1_B, o_Segment1_C, o_Segment1_D,
        o_Segment1_E, o_Segment1_F, o_Segment1_G, o_Segment2_A,
        o_Segment2_B, o_Segment2_C, o_Segment2_D, o_Segment2_E,
        o_Segment2_F, o_Segment2_G} = {14{1'bz}};

  assign {o_VGA_HSync, o_VGA_VSync, o_VGA_Red_0, o_VGA_Red_1,
        o_VGA_Red_2, o_VGA_Grn_0, o_VGA_Grn_1, o_VGA_Grn_2,
        o_VGA_Blu_0, o_VGA_Blu_1, o_VGA_Blu_2} = {11{1'bz}};

  assign {io_PMOD_1, io_PMOD_2, io_PMOD_3, io_PMOD_4,
        io_PMOD_7, io_PMOD_8, io_PMOD_9, io_PMOD_10} = {8{1'bz}};

  antrv_top #(
      .ROM_ADDR_WIDTH($clog2('h400 / 4)),
      .RAM_ADDR_WIDTH($clog2('h400 / 4)),
      .ENA_ZICSR     (ENA_ZICSR),
      .GPIO_WIDTH    (8)
  ) inst_antrv_top (
      .clk_i(i_Clk),
      .rst_n_i(1'b1),
      .gpio_pins_io({
        o_LED_4, o_LED_3, o_LED_2, o_LED_1, i_Switch_4, i_Switch_3, i_Switch_2, i_Switch_1
      }),
      .uart_rx_i(i_UART_RX),
      .uart_tx_o(o_UART_TX)
  );

endmodule
