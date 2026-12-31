module antrv_cpu #(
    parameter int IMEM_ADDR_WIDTH = 9,
    parameter int XLEN            = 32,
    parameter bit ENA_ZICSR       = 1'b1,
    parameter bit ENA_M           = 1'b1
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
    MISC_MEM = 5'b00011,
    OP_IMM   = 5'b00100,
    AUIPC    = 5'b00101,
    STORE    = 5'b01000,
    OP       = 5'b01100,
    LUI      = 5'b01101,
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
  logic               [31:0] csr_mepc;
  logic               [31:0] csr_operand;
  logic               [31:0] csr_write_data;
  logic                      csr_instruction;
  logic                      csr_supported;
  logic                      csr_we;
  logic                      unsupported_m;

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

  assign dmem_req_o = state == ALU && (opcode == LOAD || opcode == STORE) &&
                      (alu_result_valid || memory_pending) && !dmem_rdata_valid;
  assign dmem_we_o = opcode == STORE && dmem_req_o;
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
        dmem_wdata_o = latched_rf_rdata;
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
          AUIPC, JALR, JAL: alu_ina = pc;
          default: alu_ina = {XLEN{1'b0}};
        endcase

        case (opcode)
          LOAD, OP_IMM: alu_inb = immI;
          AUIPC, LUI: alu_inb = immU;
          STORE: alu_inb = immS;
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
    end else begin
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
  assign rf_we = unsupported_m ? 1'b0 :
                 opcode == LOAD ? dmem_rdata_valid :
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
    rf_wdata = opcode == LOAD ? load_data : csr_instruction ? csr_mepc : alu_result;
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

  // Only mepc is implemented; trap handling and other CSRs are not yet present.
  assign csr_instruction = opcode == SYSTEM && funct3 != 3'b000;
  assign csr_supported = ENA_ZICSR && csr_instruction &&
                         imem_data_i[31:20] == 12'h341 && funct3[1:0] != 2'b00;
  assign unsupported_m = opcode == OP && funct7 == 7'b0000001 && !ENA_M;

  if (ENA_ZICSR) begin : gen_zicsr
    assign csr_operand = funct3[2] ? {27'b0, rs1} : rf_rdata;
    assign csr_we = csr_supported && state == ALU && alu_result_valid &&
                    (funct3[1:0] == 2'b01 || rs1 != 5'b0);

    always_comb begin
      case (funct3[1:0])
        2'b01:   csr_write_data = csr_operand;
        2'b10:   csr_write_data = csr_mepc | csr_operand;
        2'b11:   csr_write_data = csr_mepc & ~csr_operand;
        default: csr_write_data = csr_mepc;
      endcase
      csr_write_data[1:0] = 2'b00;
    end

    always_ff @(posedge clk_i or negedge rst_n_i) begin
      if (!rst_n_i) csr_mepc <= 32'b0;
      else if (csr_we) csr_mepc <= csr_write_data;
    end
  end else begin : gen_no_zicsr
    assign csr_operand = 32'b0;
    assign csr_we = 1'b0;
    assign csr_write_data = 32'b0;
    assign csr_mepc = 32'b0;
  end

  antrv_regfile #(
      .ADDR_WIDTH(5),
      .DATA_WIDTH(XLEN)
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
        LOAD, AUIPC, STORE, LUI, JALR, JAL, SYSTEM: alu_operation = antrv_pkg::ALU_ADD;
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
            state <= (opcode == OP || opcode == STORE) ? LATCH_RF :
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
          end else begin
            latch_rf_wait <= 1'b0;
            state         <= ALU;
          end
        end

        // ALU: Execute the instruction and complete memory operations.
        ALU: begin
          if ((csr_instruction && !csr_supported) || unsupported_m) begin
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
          end else if (alu_result_valid && !(csr_instruction && !csr_supported) && !unsupported_m) begin
            dmem_rdata_valid <= opcode != LOAD && opcode != STORE;
            // Prevent zero-distance shifts from completing again after reset.
            alu_input_ready  <= 1'b0;
          end
        end
      endcase
    end
  end

endmodule
