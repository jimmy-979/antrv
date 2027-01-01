module antrv_cpu #(
    parameter int IMEM_ADDR_WIDTH = 9,
    parameter int XLEN            = 32,
    parameter bit ENA_ZICSR       = 1'b1,
    parameter bit ENA_M           = 1'b1,
    parameter bit ENA_F           = 1'b1
) (
    input  logic                       clk_i,
    input  logic                       rst_n_i,
    output logic [IMEM_ADDR_WIDTH-1:0] imem_addr_o,
    input  logic [               31:0] imem_data_i,
    output logic                       dmem_we_o,
    output logic [                3:0] dmem_wmask_o,
    output logic [               31:0] dmem_addr_o,
    output logic [               31:0] dmem_wdata_o,
    input  logic [               31:0] dmem_rdata_i,
    output logic                       dmem_req_o,
    input  logic                       dmem_ready_i
);

  localparam logic [11:0] CsrFflags  = 12'h001;
  localparam logic [11:0] CsrFrm     = 12'h002;
  localparam logic [11:0] CsrFcsr    = 12'h003;
  localparam logic [11:0] CsrMstatus = 12'h300;
  localparam logic [11:0] CsrMepc    = 12'h341;

  logic [XLEN-1:0] pc;
  logic [XLEN-1:0] next_pc;
  // Instruction decoding
  logic [     4:0] rs1;
  logic [     4:0] rs2;
  logic [     4:0] rd;
  logic [     2:0] funct3;
  logic [     6:0] funct7;
  typedef enum logic [4:0] {
    LOAD     = 5'b00000,
    LOAD_FP  = 5'b00001,
    MISC_MEM = 5'b00011,
    OP_IMM   = 5'b00100,
    AUIPC    = 5'b00101,
    STORE    = 5'b01000,
    STORE_FP = 5'b01001,
    OP       = 5'b01100,
    LUI      = 5'b01101,
    MADD     = 5'b10000,
    MSUB     = 5'b10001,
    NMSUB    = 5'b10010,
    NMADD    = 5'b10011,
    OP_FP    = 5'b10100,
    BRANCH   = 5'b11000,
    JALR     = 5'b11001,
    JAL      = 5'b11011,
    SYSTEM   = 5'b11100
  } opcode_t;
  opcode_t            opcode;
  logic    [    31:0] immI;
  logic    [    31:0] immS;
  logic    [    31:0] immB;
  logic    [    31:0] immU;
  logic    [    31:0] immJ;
  // ALU
  logic    [XLEN-1:0] alu_ina;
  logic    [XLEN-1:0] alu_inb;
  logic    [XLEN-1:0] alu_result;
  logic               alu_zero;
  logic               latched_alu_zero;
  logic               alu_carry_out;
  logic               latched_alu_carry_out;
  logic               signed_less;
  logic               latched_signed_less;
  // Register file
  logic    [XLEN-1:0] rf_wdata;
  logic    [XLEN-1:0] rf_rdata;
  logic    [XLEN-1:0] latched_rf_rdata;
  logic    [     4:0] rf_raddr;
  logic    [     1:0] load_offset;
  logic    [    15:0] load_half;
  logic    [     7:0] load_byte;
  logic               load_sign;
  logic    [    31:0] load_data;
  logic    [    63:0] fp_rdata;
  logic               fp_we;
  logic               fmv_w_x;
  logic               fmv_x_w;
  logic               fclass_s;
  logic               fsgnj_s;
  logic               fminmax_s;
  logic               fcompare_s;
  logic               fcvt_to_int;
  logic               fcvt_to_float;
  logic               fp_convert;
  logic               fp_convert_started;
  logic               fp_convert_done;
  logic    [     2:0] fp_rounding;
  logic    [    31:0] fp_convert_result;
  logic    [     4:0] fp_convert_flags;
  logic               fp_complete;
  logic               fp_add;
  logic               fp_add_started;
  logic               fp_add_done;
  logic    [    31:0] fp_add_result;
  logic    [     4:0] fp_add_flags;
  logic               fp_mul;
  logic               fp_fused_valid;
  logic               fp_mul_operation;
  logic               fp_mul_started;
  logic               fp_mul_done;
  logic    [    31:0] fp_mul_result;
  logic    [     4:0] fp_mul_flags;
  logic               fp_div;
  logic               fp_sqrt;
  logic               fp_divsqrt_started;
  logic               fp_divsqrt_done;
  logic    [    31:0] fp_divsqrt_result;
  logic    [     4:0] fp_divsqrt_flags;
  logic    [     4:0] fp_exception_flags;
  logic               fp_binary;
  logic    [    63:0] fp_operand_a;
  logic    [    63:0] fp_operand_b;
  logic    [    63:0] fp_operand_c;
  logic               fp_third_phase;
  logic    [    31:0] fp_result;
  logic    [     4:0] fp_flags;
  logic               fp_flags_we;
  logic    [    31:0] fp_class_value;
  logic    [     9:0] fp_class_result;
  logic               fp_fused;
  logic               fp_load;
  logic               fp_store;
  logic               memory_load;
  logic               memory_store;
  // Control
  typedef enum logic [1:0] {
    INSTR,
    PC,
    ALU,
    LATCH_RF
  } state_t;
  logic               [ 1:0] instr_wait;
  logic                      latch_rf_wait;
  logic                      dmem_rdata_valid;
  state_t                    state;
  logic                      pc_update;
  logic                      rf_sel_rs2;
  logic                      alu_input_ready;
  antrv_pkg::alu_op_t        alu_operation;
  logic                      alu_result_valid;
  logic                      rf_we;
  logic                      memory_pending;
  logic               [31:0] memory_addr;
  logic               [11:0] csr_addr;
  logic               [31:0] csr_mepc;
  logic               [ 1:0] csr_mstatus_fs;
  logic               [ 7:0] csr_fcsr;
  logic               [31:0] csr_read_data;
  logic               [31:0] csr_operand;
  logic               [31:0] csr_write_data;
  logic                      csr_instruction;
  logic                      csr_supported;
  logic                      csr_we;
  logic                      unsupported_m;
  logic                      unsupported_fp;

  // ---------------------------- PC generation ---------------------------- //
  always_ff @(posedge clk_i or negedge rst_n_i) begin
    if (!rst_n_i) begin
      pc <= XLEN'(32'h8000_0000);
    end else if (pc_update) begin
      pc <= next_pc;
    end
  end

  always_ff @(posedge clk_i or negedge rst_n_i) begin
    if (!rst_n_i) begin
      next_pc <= {XLEN{1'b0}};
    end else if (state == PC && alu_result_valid) begin
      next_pc <= opcode == JALR ? {alu_result[XLEN-1:1], 1'b0} : alu_result;
    end
  end

  // ---------------------- Instruction / Data buses ----------------------- //
  assign imem_addr_o = pc[IMEM_ADDR_WIDTH+1:2];

  assign memory_load = opcode == LOAD || fp_load;
  assign memory_store = opcode == STORE || fp_store;
  assign dmem_req_o = state == ALU && (memory_load || memory_store) && !unsupported_fp &&
                      (alu_result_valid || memory_pending) && !dmem_rdata_valid;
  assign dmem_we_o = memory_store && dmem_req_o;
  assign dmem_addr_o = memory_pending ? memory_addr : alu_result;

  always_ff @(posedge clk_i or negedge rst_n_i) begin
    if (!rst_n_i) begin
      memory_pending <= 1'b0;
      memory_addr <= 32'b0;
    end else if (dmem_req_o) begin
      memory_pending <= !dmem_ready_i;
      if (!memory_pending) memory_addr <= alu_result;
    end
  end

  always_comb begin
    case (funct3)
      3'b000: begin
        dmem_wmask_o = 4'b0001 << dmem_addr_o[1:0];
        dmem_wdata_o = {4{latched_rf_rdata[7:0]}};
      end
      3'b001: begin
        dmem_wmask_o = dmem_addr_o[1] ? 4'b1100 : 4'b0011;
        dmem_wdata_o = {2{latched_rf_rdata[15:0]}};
      end
      default: begin
        dmem_wmask_o = 4'b1111;
        dmem_wdata_o = fp_store ? fp_rdata[31:0] : latched_rf_rdata;
      end
    endcase
  end

  // ------------------------ Instruction decoding ------------------------- //
  // Register fields
  assign rs1 = imem_data_i[19:15];
  assign rs2 = imem_data_i[24:20];
  assign rd = imem_data_i[11:7];
  // Function fields
  assign funct3 = imem_data_i[14:12];
  assign funct7 = imem_data_i[31:25];
  // Opcode
  assign opcode = opcode_t'(imem_data_i[1:0] == 2'b11 ? imem_data_i[6:2] : 5'b11111);
  // Immediate fields
  assign immI = {{20{imem_data_i[31]}}, imem_data_i[31:20]};
  assign immS = {{20{imem_data_i[31]}}, imem_data_i[31:25], imem_data_i[11:7]};
  assign immB = {
    {19{imem_data_i[31]}},
    imem_data_i[31],
    imem_data_i[7],
    imem_data_i[30:25],
    imem_data_i[11:8],
    1'b0
  };
  assign immU = {imem_data_i[31:12], 12'b0};
  assign immJ = {
    {11{imem_data_i[31]}},
    imem_data_i[31],
    imem_data_i[19:12],
    imem_data_i[20],
    imem_data_i[30:21],
    1'b0
  };

  // --------------------------------- ALU --------------------------------- //
  logic branch_taken;
  always_comb begin
    case (funct3[2:1])
      2'b00:   branch_taken = latched_alu_zero ^ funct3[0];
      2'b10:   branch_taken = latched_signed_less ^ funct3[0];
      2'b11:   branch_taken = !latched_alu_carry_out ^ funct3[0];
      default: branch_taken = 1'b1;
    endcase
  end

  always_comb begin
    alu_ina = {XLEN{1'b0}};
    alu_inb = {XLEN{1'b0}};

    unique case (state)
      PC: begin
        alu_ina = opcode == JALR ? rf_rdata : pc;

        case (opcode)
          JALR:    alu_inb = immI;
          JAL:     alu_inb = immJ;
          BRANCH:  alu_inb = branch_taken ? immB : XLEN'(32'd4);
          default: alu_inb = XLEN'(32'd4);
        endcase
      end

      default: begin
        case (opcode)
          LOAD, OP_IMM, STORE, OP, BRANCH: alu_ina = rf_rdata;
          LOAD_FP, STORE_FP: alu_ina = rs1 == 5'b0 ? '0 : rf_rdata;
          AUIPC, JALR, JAL: alu_ina = pc;
          default: alu_ina = {XLEN{1'b0}};
        endcase

        case (opcode)
          LOAD, LOAD_FP, OP_IMM: alu_inb = immI;
          AUIPC, LUI: alu_inb = immU;
          STORE, STORE_FP: alu_inb = immS;
          OP, BRANCH: alu_inb = latched_rf_rdata;
          JALR, JAL: alu_inb = XLEN'(32'd4);
          default: alu_inb = {XLEN{1'b0}};
        endcase
      end
    endcase
  end

  assign signed_less = (alu_ina[XLEN-1] != alu_inb[XLEN-1]) ? alu_ina[XLEN-1] : alu_result[XLEN-1];

  always_ff @(posedge clk_i or negedge rst_n_i) begin
    if (!rst_n_i) begin
      latched_rf_rdata      <= {XLEN{1'b0}};
      latched_alu_zero      <= 1'b0;
      latched_alu_carry_out <= 1'b0;
      latched_signed_less   <= 1'b0;
      load_offset           <= 2'b0;
      fp_operand_a          <= 64'b0;
      fp_operand_b          <= 64'b0;
      fp_operand_c          <= 64'b0;
      fp_third_phase        <= 1'b0;
      fp_convert_started    <= 1'b0;
      fp_add_started        <= 1'b0;
      fp_mul_started        <= 1'b0;
      fp_divsqrt_started    <= 1'b0;
    end else begin
      if (state != ALU) fp_convert_started <= 1'b0;
      else if (fp_convert && !unsupported_fp) fp_convert_started <= 1'b1;
      if (state != ALU) fp_add_started <= 1'b0;
      else if (fp_add && !unsupported_fp) fp_add_started <= 1'b1;
      if (state != ALU) fp_mul_started <= 1'b0;
      else if (fp_mul_operation && !unsupported_fp) fp_mul_started <= 1'b1;
      if (state != ALU) fp_divsqrt_started <= 1'b0;
      else if ((fp_div || fp_sqrt) && !unsupported_fp) fp_divsqrt_started <= 1'b1;
      if (fp_binary && state == PC && alu_result_valid) begin
        fp_operand_a <= fp_rdata;
      end
      if (state != LATCH_RF) fp_third_phase <= 1'b0;
      else if (fp_fused_valid && latch_rf_wait && !fp_third_phase) fp_third_phase <= 1'b1;
      if (fp_binary && state == LATCH_RF && latch_rf_wait && !fp_third_phase) begin
        fp_operand_b <= fp_rdata;
      end
      if (fp_fused_valid && state == LATCH_RF && latch_rf_wait && fp_third_phase)
        fp_operand_c <= fp_rdata;
      if (state == LATCH_RF) begin
        latched_rf_rdata <= rf_rdata;
      end
      if (opcode == LOAD && state == ALU && alu_result_valid) begin
        load_offset <= alu_result[1:0];
      end
      if (state == ALU && alu_result_valid) begin
        latched_signed_less <= signed_less;
      end
      if (alu_result_valid) begin
        latched_alu_zero      <= alu_zero;
        latched_alu_carry_out <= alu_carry_out;
      end
    end
  end

  antrv_alu #(
      .DATA_WIDTH(XLEN),
      .ENA_M     (ENA_M)
  ) inst_alu (
      .clk_i      (clk_i),
      .rst_n_i    (rst_n_i),
      .ina_i      (alu_ina),
      .inb_i      (alu_inb),
      .in_ready_i (alu_input_ready),
      .operation_i(alu_operation),
      .res_o      (alu_result),
      .res_valid_o(alu_result_valid),
      .zero_o     (alu_zero),
      .carry_out_o(alu_carry_out)
  );

  // ---------------------------- Register file ---------------------------- //
  assign rf_we = (unsupported_m || unsupported_fp) ? 1'b0 :
                 opcode == LOAD ? dmem_rdata_valid :
                 (fp_load || fp_store || fp_fused) ? 1'b0 :
                 opcode == OP_FP ? (fmv_x_w || fclass_s || fcompare_s || fcvt_to_int) &&
                                   fp_complete && state == ALU :
                 opcode == SYSTEM && funct3 != 3'b000 ?
                 csr_supported && alu_result_valid && state == ALU :
                 opcode != BRANCH && opcode != STORE && opcode != MISC_MEM &&
                 alu_result_valid && state == ALU;
  assign rf_raddr = rf_sel_rs2 ? rs2 : rs1;
  assign load_half = load_offset[1] ? dmem_rdata_i[31:16] : dmem_rdata_i[15:0];
  assign load_byte = load_offset[0] ? load_half[15:8] : load_half[7:0];
  assign load_sign = !funct3[2] && (funct3[0] ? load_half[15] : load_byte[7]);

  always_comb begin
    case (funct3[1:0])
      2'b00:   load_data = {{24{load_sign}}, load_byte};
      2'b01:   load_data = {{16{load_sign}}, load_half};
      default: load_data = dmem_rdata_i;
    endcase
  end

  always_comb begin
    rf_wdata = opcode == LOAD ? load_data : csr_instruction ? csr_read_data :
               fmv_x_w ? fp_rdata[31:0] : fclass_s ? {22'b0, fp_class_result} :
               fcvt_to_int ? fp_convert_result : fcompare_s ? fp_result : alu_result;
    if (opcode == OP_IMM || (opcode == OP && funct7 != 7'b0000001)) begin
      case (funct3)
        3'b010: begin
          rf_wdata = {XLEN{1'b0}};
          rf_wdata[0] = signed_less;
        end
        3'b011: begin
          rf_wdata = {XLEN{1'b0}};
          rf_wdata[0] = !alu_carry_out;
        end
        default: ;
      endcase
    end
  end

  // mstatus implements only FS and SD; trap handling is not yet implemented.
  assign csr_instruction = opcode == SYSTEM && funct3 != 3'b000;
  assign csr_addr = imem_data_i[31:20];
  assign csr_supported = ENA_ZICSR && csr_instruction &&
                         funct3[1:0] != 2'b00 &&
                         (csr_addr == CsrMepc || csr_addr == CsrMstatus ||
                          (ENA_F && csr_mstatus_fs != 2'b00 &&
                           (csr_addr == CsrFflags || csr_addr == CsrFrm ||
                            csr_addr == CsrFcsr)));
  assign unsupported_m = opcode == OP && funct7 == 7'b0000001 && !ENA_M;
  assign fmv_w_x = opcode == OP_FP && funct7 == 7'b1111000 && rs2 == 5'b0 && funct3 == 3'b000;
  assign fmv_x_w = opcode == OP_FP && funct7 == 7'b1110000 && rs2 == 5'b0 && funct3 == 3'b000;
  assign fclass_s = opcode == OP_FP && funct7 == 7'b1110000 && rs2 == 5'b0 && funct3 == 3'b001;
  assign fsgnj_s = opcode == OP_FP && funct7 == 7'b0010000 && funct3 <= 3'b010;
  assign fminmax_s = opcode == OP_FP && funct7 == 7'b0010100 && funct3 <= 3'b001;
  assign fcompare_s = opcode == OP_FP && funct7 == 7'b1010000 && funct3 <= 3'b010;
  assign fp_rounding = funct3 == 3'b111 ? csr_fcsr[7:5] : funct3;
  assign fcvt_to_int = opcode == OP_FP && funct7 == 7'b1100000 &&
                       rs2 <= 5'd1 && fp_rounding <= 3'b100 &&
                       (funct3 <= 3'b100 || funct3 == 3'b111);
  assign fcvt_to_float = opcode == OP_FP && funct7 == 7'b1101000 &&
                         rs2 <= 5'd1 && fp_rounding <= 3'b100 &&
                         (funct3 <= 3'b100 || funct3 == 3'b111);
  assign fp_convert = fcvt_to_int || fcvt_to_float;
  assign fp_add = opcode == OP_FP && (funct7 == 7'b0000000 || funct7 == 7'b0000100) &&
                  fp_rounding <= 3'b100 && (funct3 <= 3'b100 || funct3 == 3'b111);
  assign fp_mul = opcode == OP_FP && funct7 == 7'b0001000 &&
                  fp_rounding <= 3'b100 && (funct3 <= 3'b100 || funct3 == 3'b111);
  assign fp_fused_valid = fp_fused && imem_data_i[26:25] == 2'b00 &&
                          fp_rounding <= 3'b100 && (funct3 <= 3'b100 || funct3 == 3'b111);
  assign fp_mul_operation = fp_mul || fp_fused_valid;
  assign fp_div = opcode == OP_FP && funct7 == 7'b0001100 &&
                  fp_rounding <= 3'b100 && (funct3 <= 3'b100 || funct3 == 3'b111);
  assign fp_sqrt = opcode == OP_FP && funct7 == 7'b0101100 && rs2 == 0 &&
                   fp_rounding <= 3'b100 && (funct3 <= 3'b100 || funct3 == 3'b111);
  assign fp_complete = fp_convert ? fp_convert_done : fp_add ? fp_add_done :
                       fp_mul_operation ? fp_mul_done : (fp_div || fp_sqrt) ? fp_divsqrt_done :
                       alu_result_valid;
  assign fp_exception_flags = fp_convert ? fp_convert_flags : fp_add ? fp_add_flags :
                              fp_mul_operation ? fp_mul_flags :
                              (fp_div || fp_sqrt) ? fp_divsqrt_flags :
                              fp_flags;
  assign fp_binary = fsgnj_s || fminmax_s || fcompare_s || fp_add || fp_mul_operation || fp_div;
  assign fp_fused = opcode == MADD || opcode == MSUB || opcode == NMSUB || opcode == NMADD;
  assign fp_load = opcode == LOAD_FP;
  assign fp_store = opcode == STORE_FP;
  assign unsupported_fp = (fp_fused && (!ENA_F || csr_mstatus_fs == 2'b00 || !fp_fused_valid)) ||
                          ((opcode == OP_FP || fp_load || fp_store) &&
                           (!ENA_F || csr_mstatus_fs == 2'b00 ||
                            (opcode == OP_FP &&
                             !(fmv_w_x || fmv_x_w || fclass_s || fp_binary || fp_convert ||
                               fp_sqrt)) ||
                            ((fp_load || fp_store) && funct3 != 3'b010)));
  assign fp_we = !unsupported_fp && state == ALU &&
                 (((fmv_w_x || fsgnj_s || fminmax_s || fcvt_to_float || fp_add || fp_mul_operation ||
                    fp_div || fp_sqrt) && fp_complete) ||
                  (fp_load && dmem_rdata_valid));
  assign fp_flags_we = !unsupported_fp && state == ALU && fp_complete &&
                       (fminmax_s || fcompare_s || fp_convert || fp_add || fp_mul_operation ||
                        fp_div || fp_sqrt);

  // A non-NaN-boxed single-precision operand is treated as a canonical quiet NaN.
  assign fp_class_value = &fp_rdata[63:32] ? fp_rdata[31:0] : 32'h7fc0_0000;
  // Bits 0-9: -inf, -normal, -subnormal, -zero, +zero, +subnormal, +normal, +inf, sNaN, qNaN.
  always_comb begin
    fp_class_result = 10'b0;
    if (&fp_class_value[30:23]) begin
      if (|fp_class_value[22:0]) begin
        fp_class_result[fp_class_value[22] ? 9 : 8] = 1'b1;
      end else begin
        fp_class_result[fp_class_value[31] ? 0 : 7] = 1'b1;
      end
    end else if (~|fp_class_value[30:23]) begin
      if (|fp_class_value[22:0]) begin
        fp_class_result[fp_class_value[31] ? 2 : 5] = 1'b1;
      end else begin
        fp_class_result[fp_class_value[31] ? 3 : 4] = 1'b1;
      end
    end else begin
      fp_class_result[fp_class_value[31] ? 1 : 6] = 1'b1;
    end
  end

  if (ENA_F && ENA_ZICSR) begin : gen_fp_regs
    antrv_fp_divsqrt inst_fp_divsqrt (
        .clk_i     (clk_i),
        .rst_n_i   (rst_n_i),
        .start_i   (state == ALU && (fp_div || fp_sqrt) && !unsupported_fp && !fp_divsqrt_started),
        .sqrt_i    (fp_sqrt),
        .rounding_i(fp_rounding),
        .ina_i     (fp_sqrt ? fp_rdata : fp_operand_a),
        .inb_i     (fp_operand_b),
        .done_o    (fp_divsqrt_done),
        .result_o  (fp_divsqrt_result),
        .flags_o   (fp_divsqrt_flags)
    );

    antrv_fp_mul inst_fp_mul (
        .clk_i           (clk_i),
        .rst_n_i         (rst_n_i),
        .start_i         (state == ALU && fp_mul_operation && !unsupported_fp && !fp_mul_started),
        .fused_i         (fp_fused_valid),
        .negate_product_i(opcode[1]),
        .negate_addend_i (opcode[0]),
        .rounding_i      (fp_rounding),
        .ina_i           (fp_operand_a),
        .inb_i           (fp_operand_b),
        .inc_i           (fp_operand_c),
        .done_o          (fp_mul_done),
        .result_o        (fp_mul_result),
        .flags_o         (fp_mul_flags)
    );

    antrv_fp_add inst_fp_add (
        .clk_i     (clk_i),
        .rst_n_i   (rst_n_i),
        .start_i   (state == ALU && fp_add && !unsupported_fp && !fp_add_started),
        .subtract_i(funct7[2]),
        .rounding_i(fp_rounding),
        .ina_i     (fp_operand_a),
        .inb_i     (fp_operand_b),
        .done_o    (fp_add_done),
        .result_o  (fp_add_result),
        .flags_o   (fp_add_flags)
    );

    antrv_fp_convert inst_fp_convert (
        .clk_i     (clk_i),
        .rst_n_i   (rst_n_i),
        .start_i   (state == ALU && fp_convert && !unsupported_fp && !fp_convert_started),
        .to_float_i(fcvt_to_float),
        .unsigned_i(rs2[0]),
        .rounding_i(fp_rounding),
        .integer_i (rs1 == 5'b0 ? 32'b0 : rf_rdata[31:0]),
        .float_i   (fp_rdata),
        .done_o    (fp_convert_done),
        .result_o  (fp_convert_result),
        .flags_o   (fp_convert_flags)
    );

    antrv_fpu inst_fpu (
        .ina_i   (fp_operand_a),
        .inb_i   (fp_operand_b),
        .funct7_i(funct7),
        .funct3_i(funct3),
        .result_o(fp_result),
        .flags_o (fp_flags)
    );

    antrv_regfile #(
        .ADDR_WIDTH(5),
        .DATA_WIDTH(64),
        .ZERO_REG  (1'b0)
    ) inst_fp_regfile (
        .wclk_i(clk_i),
        .rclk_i(clk_i),
        .we_i(fp_we),
        .waddr_i(rd),
        .wdata_i({
          32'hffff_ffff,
          fp_load ? dmem_rdata_i : fp_add ? fp_add_result :
                                fp_mul_operation ? fp_mul_result :
                                (fp_div || fp_sqrt) ? fp_divsqrt_result :
                                fcvt_to_float ? fp_convert_result :
                                fp_binary ? fp_result :
                                rs1 == 5'b0 ? 32'b0 : rf_rdata[31:0]
        }),
        .raddr_i(fp_fused_valid && state == LATCH_RF && fp_third_phase ? imem_data_i[31:27] :
                 fp_store || (fp_binary && state == LATCH_RF) ? rs2 : rs1),
        .rdata_o(fp_rdata)
    );
  end else begin : gen_no_fp_regs
    assign fp_rdata = 64'b0;
    assign fp_result = 32'b0;
    assign fp_flags = 5'b0;
    assign fp_convert_done = 1'b0;
    assign fp_convert_result = 32'b0;
    assign fp_convert_flags = 5'b0;
    assign fp_add_done = 1'b0;
    assign fp_add_result = 32'b0;
    assign fp_add_flags = 5'b0;
    assign fp_mul_done = 1'b0;
    assign fp_mul_result = 32'b0;
    assign fp_mul_flags = 5'b0;
    assign fp_divsqrt_done = 1'b0;
    assign fp_divsqrt_result = 32'b0;
    assign fp_divsqrt_flags = 5'b0;
  end

  if (ENA_ZICSR) begin : gen_zicsr
    assign csr_operand = funct3[2] ? {27'b0, rs1} : rf_rdata;
    assign csr_we = csr_supported && state == ALU && alu_result_valid &&
                    (funct3[1:0] == 2'b01 || rs1 != 5'b0);

    always_comb begin
      case (csr_addr)
        CsrFflags:  csr_read_data = {27'b0, csr_fcsr[4:0]};
        CsrFrm:     csr_read_data = {29'b0, csr_fcsr[7:5]};
        CsrFcsr:    csr_read_data = {24'b0, csr_fcsr};
        CsrMstatus: csr_read_data = {csr_mstatus_fs == 2'b11, 16'b0, csr_mstatus_fs, 13'b0};
        CsrMepc:    csr_read_data = csr_mepc;
        default:    csr_read_data = 32'b0;
      endcase
    end

    always_comb begin
      case (funct3[1:0])
        2'b01:   csr_write_data = csr_operand;
        2'b10:   csr_write_data = csr_read_data | csr_operand;
        2'b11:   csr_write_data = csr_read_data & ~csr_operand;
        default: csr_write_data = csr_read_data;
      endcase
      case (csr_addr)
        CsrFflags: csr_write_data = {27'b0, csr_write_data[4:0]};
        CsrFrm: csr_write_data = {29'b0, csr_write_data[2:0]};
        CsrFcsr: csr_write_data = {24'b0, csr_write_data[7:0]};
        CsrMstatus:
        csr_write_data = {
          ENA_F && csr_write_data[14:13] == 2'b11,
          16'b0,
          ENA_F ? csr_write_data[14:13] : 2'b00,
          13'b0
        };
        CsrMepc: csr_write_data[1:0] = 2'b00;
        default: ;
      endcase
    end

    always_ff @(posedge clk_i or negedge rst_n_i) begin
      if (!rst_n_i) begin
        csr_mepc       <= 32'b0;
        csr_mstatus_fs <= 2'b00;
        csr_fcsr       <= 8'b0;
      end else if (fp_we || fp_flags_we) begin
        if (fp_we || (|(fp_exception_flags & ~csr_fcsr[4:0]))) csr_mstatus_fs <= 2'b11;
        if (fp_flags_we) csr_fcsr[4:0] <= csr_fcsr[4:0] | fp_exception_flags;
      end else if (csr_we) begin
        case (csr_addr)
          CsrFflags: begin
            csr_fcsr[4:0]  <= csr_write_data[4:0];
            csr_mstatus_fs <= 2'b11;
          end
          CsrFrm: begin
            csr_fcsr[7:5]  <= csr_write_data[2:0];
            csr_mstatus_fs <= 2'b11;
          end
          CsrFcsr: begin
            csr_fcsr       <= csr_write_data[7:0];
            csr_mstatus_fs <= 2'b11;
          end
          CsrMstatus: csr_mstatus_fs <= csr_write_data[14:13];
          CsrMepc:    csr_mepc <= csr_write_data;
          default: ;
        endcase
      end
    end
  end else begin : gen_no_zicsr
    assign csr_mstatus_fs = 2'b00;
    assign csr_fcsr = 8'b0;
    assign csr_read_data = 32'b0;
    assign csr_operand = 32'b0;
    assign csr_we = 1'b0;
    assign csr_write_data = 32'b0;
    assign csr_mepc = 32'b0;
  end

  antrv_regfile #(
      .ADDR_WIDTH(5),
      .DATA_WIDTH(XLEN),
      .ZERO_REG  (1'b1)
  ) inst_regfile (
      .wclk_i (clk_i),
      .rclk_i (clk_i),
      .we_i   (rf_we),
      .waddr_i(rd),
      .wdata_i(rf_wdata),
      .raddr_i(rf_raddr),
      .rdata_o(rf_rdata)
  );

  // ------------------------------- Control ------------------------------- //
  always_comb begin
    if (state == PC) begin
      alu_operation = antrv_pkg::ALU_ADD;
    end else begin
      case (opcode)
        LOAD, LOAD_FP, AUIPC, STORE, STORE_FP, LUI, JALR, JAL, SYSTEM:
        alu_operation = antrv_pkg::ALU_ADD;
        OP_IMM: begin
          case (funct3)
            3'b000: alu_operation = antrv_pkg::ALU_ADD;  // ADDI
            3'b010, 3'b011: alu_operation = antrv_pkg::ALU_SUB;  // SLTI / SLTIU
            3'b100: alu_operation = antrv_pkg::ALU_XOR;  // XORI
            3'b110: alu_operation = antrv_pkg::ALU_OR;  // ORI
            3'b111: alu_operation = antrv_pkg::ALU_AND;  // ANDI
            3'b001: alu_operation = antrv_pkg::ALU_SLL;  // SLLI
            3'b101: alu_operation = funct7[5] ? antrv_pkg::ALU_SRA : antrv_pkg::ALU_SRL;
            default: alu_operation = antrv_pkg::ALU_ADD;
          endcase
        end
        OP: begin
          if (funct7 == 7'b0000001) begin
            // M-extension instructions
            unique case (funct3)
              3'b000: alu_operation = antrv_pkg::ALU_MUL;  // MUL
              3'b001: alu_operation = antrv_pkg::ALU_MULH;  // MULH
              3'b010: alu_operation = antrv_pkg::ALU_MULHSU;  // MULHSU
              3'b011: alu_operation = antrv_pkg::ALU_MULHU;  // MULHU
              3'b100: alu_operation = antrv_pkg::ALU_DIV;  // DIV
              3'b101: alu_operation = antrv_pkg::ALU_DIVU;  // DIVU
              3'b110: alu_operation = antrv_pkg::ALU_REM;  // REM
              3'b111: alu_operation = antrv_pkg::ALU_REMU;  // REMU
            endcase
          end else begin
            // Standard ALU instructions
            unique case (funct3)
              3'b000: alu_operation = funct7[5] ? antrv_pkg::ALU_SUB : antrv_pkg::ALU_ADD;
              3'b001: alu_operation = antrv_pkg::ALU_SLL;  // SLL
              3'b010, 3'b011: alu_operation = antrv_pkg::ALU_SUB;  // SLT / SLTU
              3'b100: alu_operation = antrv_pkg::ALU_XOR;  // XOR
              3'b101: alu_operation = funct7[5] ? antrv_pkg::ALU_SRA : antrv_pkg::ALU_SRL;
              3'b110: alu_operation = antrv_pkg::ALU_OR;  // OR
              3'b111: alu_operation = antrv_pkg::ALU_AND;  // AND
            endcase
          end
        end
        BRANCH: alu_operation = antrv_pkg::ALU_SUB;
        default: alu_operation = antrv_pkg::ALU_ADD;
      endcase
    end
  end

  // JALR computes its target before writing rd, which may also be rs1.
  // Branches compare operands before calculating the next PC.
  always_ff @(posedge clk_i or negedge rst_n_i) begin
    if (!rst_n_i) begin
      state            <= INSTR;
      pc_update        <= 1'b0;
      alu_input_ready  <= 1'b0;
      rf_sel_rs2       <= 1'b0;
      dmem_rdata_valid <= 1'b0;
      instr_wait       <= 2'b0;
      latch_rf_wait    <= 1'b0;
    end else begin
      // Default control outputs
      state            <= INSTR;
      pc_update        <= 1'b0;
      alu_input_ready  <= 1'b0;
      rf_sel_rs2       <= 1'b0;
      dmem_rdata_valid <= 1'b0;
      instr_wait       <= 2'b0;
      latch_rf_wait    <= 1'b0;

      unique case (state)
        // INSTR: Allow the instruction to be decoded.
        INSTR: begin
          if (&instr_wait) begin
            instr_wait <= 2'b00;
            state      <= opcode == BRANCH ? LATCH_RF : PC;
            rf_sel_rs2 <= opcode == BRANCH;
          end else begin
            instr_wait <= {instr_wait[0], 1'b1};
            state      <= INSTR;
          end
        end

        // PC: Calculate PC + 4 (or the relevant jump address).
        PC: begin
          if (alu_result_valid) begin
            state <= (opcode == OP || opcode == STORE || fp_binary) ? LATCH_RF :
                                    (opcode == BRANCH) ? INSTR : ALU;
            rf_sel_rs2 <= (opcode == OP || opcode == STORE);
            alu_input_ready <= 1'b0;
            pc_update <= opcode == BRANCH;
          end else begin
            state           <= PC;
            alu_input_ready <= 1'b1;
          end
        end

        // LATCH_RF: Allow the second register operand to be captured.
        LATCH_RF: begin
          if (!latch_rf_wait) begin
            latch_rf_wait <= 1'b1;
            state         <= LATCH_RF;
          end else if (fp_fused_valid && !fp_third_phase) begin
            latch_rf_wait <= 1'b0;
            state         <= LATCH_RF;
          end else begin
            latch_rf_wait <= 1'b0;
            state         <= ALU;
          end
        end

        // ALU: Execute the instruction and complete memory operations.
        ALU: begin
          if ((csr_instruction && !csr_supported) || unsupported_m || unsupported_fp) begin
            state           <= ALU;
            alu_input_ready <= 1'b0;
          end else if (dmem_rdata_valid) begin
            state           <= opcode == BRANCH ? PC : INSTR;
            pc_update       <= opcode != BRANCH;
            alu_input_ready <= 1'b0;
          end else begin
            state           <= ALU;
            alu_input_ready <= 1'b1;
          end

          if (memory_pending) begin
            alu_input_ready <= 1'b0;
          end

          if (dmem_req_o && dmem_ready_i) begin
            dmem_rdata_valid <= 1'b1;
            alu_input_ready  <= 1'b0;
          end else if (fp_complete && !(csr_instruction && !csr_supported) &&
                       !unsupported_m && !unsupported_fp) begin
            dmem_rdata_valid <= !memory_load && !memory_store;
            // Prevent zero-distance shifts from completing again after reset.
            alu_input_ready  <= 1'b0;
          end
        end
      endcase
    end
  end

endmodule
