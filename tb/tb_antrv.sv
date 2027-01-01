module tb_antrv #(
    parameter int GPIO_WIDTH = gpio_reg_file_pkg::GPIO_WIDTH,
    parameter bit ENA_ZICSR  = 1'b1,
    parameter bit ENA_M      = 1'b1,
    parameter bit ENA_F      = 1'b1
) ();

  logic                  clk;
  logic                  rst_n;

  logic [GPIO_WIDTH-1:0] gpio_drive_data;
  logic [GPIO_WIDTH-1:0] gpio_drive_enable;
  logic [GPIO_WIDTH-1:0] gpio_pins;

  logic                  uart_rx;
  logic                  uart_tx;

  for (genvar pin = 0; pin < GPIO_WIDTH; pin++) begin : gen_gpio_drive
    assign gpio_pins[pin] = gpio_drive_enable[pin] ? gpio_drive_data[pin] : 1'bz;
  end

  antrv_top #(
      .GPIO_WIDTH(GPIO_WIDTH),
      .ENA_ZICSR (ENA_ZICSR),
      .ENA_M     (ENA_M),
      .ENA_F     (ENA_F)
  ) inst_antrv (
      .clk_i       (clk),
      .rst_n_i     (rst_n),
      .gpio_pins_io(gpio_pins),
      .uart_rx_i   (uart_rx),
      .uart_tx_o   (uart_tx)
  );

endmodule
