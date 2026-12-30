
module antrv_apb3_decoder #(
    parameter int          N            = 2,
    parameter logic [31:0] BASE_ADDR[N] = '{default: 32'b0},
    parameter logic [31:0] SIZE     [N] = '{default: 32'b0}
) (
    // APB master
    apb3_intf.slave m_apb,

    // APB slaves
    apb3_intf.master s_apb[N]
);

  // ------------------------------------------------------------
  // Address decoding
  // ------------------------------------------------------------

  logic [N-1:0] slave_sel;

  always_comb begin
    slave_sel = '0;

    for (int i = 0; i < N; i++) begin
      slave_sel[i] = (m_apb.PADDR >= BASE_ADDR[i]) && (m_apb.PADDR < BASE_ADDR[i] + SIZE[i]);
    end
  end

  // ------------------------------------------------------------
  // Slave connections
  // ------------------------------------------------------------

  logic [N-1:0]       slave_ready;
  logic [N-1:0]       slave_error;
  logic [N-1:0][31:0] slave_rdata;

  for (genvar i = 0; i < N; i++) begin : gen_slaves

    assign s_apb[i].PSEL    = m_apb.PSEL & slave_sel[i];
    assign s_apb[i].PENABLE = m_apb.PENABLE;
    assign s_apb[i].PWRITE  = m_apb.PWRITE;
    assign s_apb[i].PADDR   = m_apb.PADDR - BASE_ADDR[i];
    assign s_apb[i].PWDATA  = m_apb.PWDATA;

    // Collect slave responses
    assign slave_ready[i] = s_apb[i].PREADY;
    assign slave_error[i] = s_apb[i].PSLVERR;
    assign slave_rdata[i] = s_apb[i].PRDATA;

  end

  // ------------------------------------------------------------
  // APB master response
  // ------------------------------------------------------------

  always_comb begin

    // Default response
    m_apb.PREADY  = !(|slave_sel);
    m_apb.PRDATA  = '0;
    m_apb.PSLVERR = m_apb.PSEL && !(|slave_sel);

    // Combine selected slave responses
    for (int i = 0; i < N; i++) begin
      m_apb.PREADY |= slave_sel[i] & slave_ready[i];
      m_apb.PRDATA |= slave_rdata[i] & {32{slave_sel[i]}};
      m_apb.PSLVERR |= slave_sel[i] & slave_error[i];
    end

  end

endmodule
