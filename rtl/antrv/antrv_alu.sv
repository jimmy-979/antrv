module antrv_alu #(
    parameter int DATA_WIDTH = 32,
    parameter bit ENA_M      = 1'b1
) (
    input logic                                clk_i,
    input logic                                rst_n_i,
    input logic               [DATA_WIDTH-1:0] ina_i,
    input logic               [DATA_WIDTH-1:0] inb_i,
    input logic                                in_ready_i,
    input antrv_pkg::alu_op_t                  operation_i,

    output logic [DATA_WIDTH-1:0] res_o,
    output logic                  res_valid_o,
    output logic                  zero_o,
    output logic                  carry_out_o
);

  localparam int IdxWidth = $clog2(DATA_WIDTH);

  // -------------------------- Internal signals --------------------------- //
  // Iterative state
  logic [  IdxWidth-1:0] bit_idx;
  logic [DATA_WIDTH-1:0] result;
  logic                  carry_in;
  logic                  result_valid;
  logic [  IdxWidth-1:0] m_idx;
  logic [DATA_WIDTH-1:0] m_work;
  logic [DATA_WIDTH-1:0] m_divisor;
  logic                  m_remainder_high;
  typedef enum logic [3:0] {
    M_MUL,
    M_MUL_CORR_A,
    M_MUL_CORR_B,
    M_DIV_ABS_A,
    M_DIV_ABS_B,
    M_DIV_SHIFT,
    M_DIV_SUB,
    M_DIV_RESTORE,
    M_DIV_FINISH,
    M_DIV_SIGN
  } m_state_t;
  m_state_t m_state;

  // Operation decoding
  logic                  is_sub;
  logic                  is_shift;
  logic                  is_mul;
  logic                  is_div;
  logic                  is_m;
  logic                  is_signed_div;
  logic                  is_rem;
  logic                  m_result_work;

  // Arithmetic datapath
  logic                  a_bit;
  logic                  b_bit;
  logic                  add_b_bit;
  logic                  sum;
  logic                  carry_out;
  logic [           1:0] bit_sum;

  // Result datapath
  logic                  serial_bit;
  logic [DATA_WIDTH-1:0] next_result;

  // ------------------------- Operation decoding -------------------------- //
  assign is_mul = ENA_M && (operation_i == antrv_pkg::ALU_MUL ||
                            operation_i == antrv_pkg::ALU_MULH ||
                            operation_i == antrv_pkg::ALU_MULHSU ||
                            operation_i == antrv_pkg::ALU_MULHU);
  assign is_div = ENA_M && (operation_i == antrv_pkg::ALU_DIV ||
                            operation_i == antrv_pkg::ALU_DIVU ||
                            operation_i == antrv_pkg::ALU_REM ||
                            operation_i == antrv_pkg::ALU_REMU);
  assign is_m = is_mul || is_div;
  assign is_signed_div = operation_i == antrv_pkg::ALU_DIV || operation_i == antrv_pkg::ALU_REM;
  assign is_rem = operation_i == antrv_pkg::ALU_REM || operation_i == antrv_pkg::ALU_REMU;
  assign m_result_work = operation_i == antrv_pkg::ALU_MUL ||
                         operation_i == antrv_pkg::ALU_DIV ||
                         operation_i == antrv_pkg::ALU_DIVU;
  assign is_sub = operation_i == antrv_pkg::ALU_SUB ||
                  (is_m && (m_state == M_MUL_CORR_A || m_state == M_MUL_CORR_B ||
                            m_state == M_DIV_ABS_A || m_state == M_DIV_ABS_B ||
                            m_state == M_DIV_SUB || m_state == M_DIV_SIGN));

  assign is_shift =
      (operation_i == antrv_pkg::ALU_SLL) ||
      (operation_i == antrv_pkg::ALU_SRL) ||
      (operation_i == antrv_pkg::ALU_SRA);

  // --------------------- One-bit arithmetic datapath --------------------- //
  always_comb begin
    a_bit = ina_i[bit_idx];
    b_bit = inb_i[bit_idx];
    if (is_m) begin
      a_bit = result[0];
      case (m_state)
        M_MUL:        b_bit = ina_i[bit_idx] & m_work[0];
        M_MUL_CORR_A: b_bit = inb_i[bit_idx];
        M_MUL_CORR_B: b_bit = ina_i[bit_idx];
        M_DIV_ABS_A: begin
          a_bit = 1'b0;
          b_bit = m_work[0];
        end
        M_DIV_ABS_B: begin
          a_bit = 1'b0;
          b_bit = m_divisor[0];
        end
        M_DIV_SUB, M_DIV_RESTORE: b_bit = m_divisor[bit_idx];
        M_DIV_SIGN: begin
          a_bit = 1'b0;
          b_bit = is_rem ? result[0] : m_work[0];
        end
        default: b_bit = 1'b0;
      endcase
    end
  end
  assign add_b_bit = b_bit ^ is_sub;

  assign bit_sum = {1'b0, a_bit} + {1'b0, add_b_bit} + {1'b0, carry_in};

  assign {carry_out, sum} = bit_sum;

  // --------------------------- Result datapath --------------------------- //
  always_comb begin
    // Default: arithmetic operations.
    serial_bit = sum;

    case (operation_i)
      antrv_pkg::ALU_SRA: serial_bit = result[DATA_WIDTH-1];
      antrv_pkg::ALU_SRL: serial_bit = 1'b0;

      antrv_pkg::ALU_AND: serial_bit = a_bit & b_bit;
      antrv_pkg::ALU_OR:  serial_bit = a_bit | b_bit;
      antrv_pkg::ALU_XOR: serial_bit = a_bit ^ b_bit;

      default: ;
    endcase

    // Left shifts use the opposite direction.
    if (operation_i == antrv_pkg::ALU_SLL) next_result = {result[DATA_WIDTH-2:0], 1'b0};
    else next_result = {serial_bit, result[DATA_WIDTH-1:1]};
  end

  // ------------------------ Completion detection ------------------------- //
  always_comb begin
    if (is_shift) res_valid_o = in_ready_i && (bit_idx == inb_i[IdxWidth-1:0]);
    else res_valid_o = result_valid;
  end

  assign res_o  = is_m && m_result_work ? m_work : result;

  assign zero_o = ~|res_o;

  always_ff @(posedge clk_i or negedge rst_n_i) begin
    if (!rst_n_i) begin
      carry_out_o <= 1'b0;
    end else begin
      carry_out_o <= carry_out;
    end
  end

  // ------------------------- Sequential control -------------------------- //
  always_ff @(posedge clk_i or negedge rst_n_i) begin
    if (!rst_n_i) begin
      bit_idx          <= {IdxWidth{1'b0}};
      result           <= {DATA_WIDTH{1'b0}};
      carry_in         <= 1'b0;
      result_valid     <= 1'b0;
      m_idx            <= {IdxWidth{1'b0}};
      m_work           <= {DATA_WIDTH{1'b0}};
      m_divisor        <= {DATA_WIDTH{1'b0}};
      m_remainder_high <= 1'b0;
      m_state          <= M_MUL;
    end else begin
      if (res_valid_o) begin
        // Finish the operation and clear the datapath.
        bit_idx      <= {IdxWidth{1'b0}};
        result       <= {DATA_WIDTH{1'b0}};
        carry_in     <= 1'b0;
        result_valid <= 1'b0;
        m_idx        <= {IdxWidth{1'b0}};

      end else if (!in_ready_i) begin
        // Initialize the datapath before iteration.
        bit_idx          <= {IdxWidth{1'b0}};
        result           <= is_m ? {DATA_WIDTH{1'b0}} : ina_i;
        carry_in         <= is_m ? (is_div && is_signed_div &&
                                    (ina_i[DATA_WIDTH-1] || inb_i[DATA_WIDTH-1])) : is_sub;
        result_valid     <= 1'b0;
        m_idx            <= {IdxWidth{1'b0}};
        m_work           <= is_mul ? inb_i : ina_i;
        m_divisor        <= inb_i;
        m_remainder_high <= 1'b0;
        if (is_mul) m_state <= M_MUL;
        else if (is_div && is_signed_div && ina_i[DATA_WIDTH-1]) m_state <= M_DIV_ABS_A;
        else if (is_div && is_signed_div && inb_i[DATA_WIDTH-1]) m_state <= M_DIV_ABS_B;
        else m_state <= M_DIV_SHIFT;

      end else if (is_m) begin
        case (m_state)
          M_DIV_SHIFT: begin
            m_remainder_high <= result[DATA_WIDTH-1];
            result <= {result[DATA_WIDTH-2:0], m_work[DATA_WIDTH-1]};
            carry_in <= 1'b1;
            m_state <= M_DIV_SUB;
          end
          M_DIV_FINISH: begin
            if (m_idx == IdxWidth'(DATA_WIDTH - 1)) begin
              // Division by zero returns an all-ones quotient without sign correction.
              if (is_signed_div &&
                  (is_rem ? ina_i[DATA_WIDTH-1] :
                   ((ina_i[DATA_WIDTH-1] ^ inb_i[DATA_WIDTH-1]) && (|inb_i)))) begin
                carry_in <= 1'b1;
                m_state <= M_DIV_SIGN;
              end else begin
                result_valid <= 1'b1;
              end
            end else begin
              m_idx <= m_idx + {{(IdxWidth - 1) {1'b0}}, 1'b1};
              m_state <= M_DIV_SHIFT;
            end
          end
          default: begin
            bit_idx <= bit_idx + {{(IdxWidth - 1) {1'b0}}, 1'b1};
            carry_in <= carry_out;
            case (m_state)
              M_DIV_ABS_A: m_work <= {sum, m_work[DATA_WIDTH-1:1]};
              M_DIV_ABS_B: m_divisor <= {sum, m_divisor[DATA_WIDTH-1:1]};
              M_DIV_SIGN: begin
                if (is_rem) result <= next_result;
                else m_work <= {sum, m_work[DATA_WIDTH-1:1]};
              end
              default: result <= next_result;
            endcase

            if (bit_idx == IdxWidth'(DATA_WIDTH - 1)) begin
              bit_idx <= {IdxWidth{1'b0}};
              case (m_state)
                M_MUL: begin
                  // Shift the complete partial sum and multiplier together.
                  result <= {carry_out, next_result[DATA_WIDTH-1:1]};
                  m_work <= {next_result[0], m_work[DATA_WIDTH-1:1]};
                  carry_in <= 1'b0;
                  if (m_idx == IdxWidth'(DATA_WIDTH - 1)) begin
                    // Correct the unsigned high half for signed operands.
                    if ((operation_i == antrv_pkg::ALU_MULH ||
                         operation_i == antrv_pkg::ALU_MULHSU) && ina_i[DATA_WIDTH-1]) begin
                      carry_in <= 1'b1;
                      m_state <= M_MUL_CORR_A;
                    end else if (operation_i == antrv_pkg::ALU_MULH && inb_i[DATA_WIDTH-1]) begin
                      carry_in <= 1'b1;
                      m_state <= M_MUL_CORR_B;
                    end else begin
                      result_valid <= 1'b1;
                    end
                  end else begin
                    m_idx <= m_idx + {{(IdxWidth - 1) {1'b0}}, 1'b1};
                  end
                end
                M_MUL_CORR_A: begin
                  if (operation_i == antrv_pkg::ALU_MULH && inb_i[DATA_WIDTH-1]) begin
                    carry_in <= 1'b1;
                    m_state <= M_MUL_CORR_B;
                  end else begin
                    result_valid <= 1'b1;
                  end
                end
                M_MUL_CORR_B, M_DIV_SIGN: result_valid <= 1'b1;
                M_DIV_ABS_A: begin
                  if (inb_i[DATA_WIDTH-1]) begin
                    carry_in <= 1'b1;
                    m_state <= M_DIV_ABS_B;
                  end else begin
                    m_state <= M_DIV_SHIFT;
                  end
                end
                M_DIV_ABS_B: m_state <= M_DIV_SHIFT;
                M_DIV_SUB: begin
                  // A failed subtraction must be restored before the next quotient bit.
                  if (m_remainder_high || carry_out) begin
                    m_work <= {m_work[DATA_WIDTH-2:0], 1'b1};
                    m_state <= M_DIV_FINISH;
                  end else begin
                    carry_in <= 1'b0;
                    m_state <= M_DIV_RESTORE;
                  end
                end
                M_DIV_RESTORE: begin
                  m_work <= {m_work[DATA_WIDTH-2:0], 1'b0};
                  m_state <= M_DIV_FINISH;
                end
                default: ;
              endcase
            end
          end
        endcase

      end else begin
        // Process one bit per cycle.
        bit_idx      <= bit_idx + {{(IdxWidth - 1) {1'b0}}, 1'b1};
        result       <= next_result;
        carry_in     <= carry_out;
        result_valid <= &bit_idx;
      end
    end
  end

endmodule
