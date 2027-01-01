module antrv_fpu (
    input  logic [63:0] ina_i,
    input  logic [63:0] inb_i,
    input  logic [ 6:0] funct7_i,
    input  logic [ 2:0] funct3_i,
    output logic [31:0] result_o,
    output logic [ 4:0] flags_o
);

  logic [31:0] ina;
  logic [31:0] inb;
  logic        result_sign;
  logic        ina_nan;
  logic        inb_nan;
  logic        ina_snan;
  logic        inb_snan;
  logic        both_zero;
  logic        equal;
  logic        less;

  assign ina = &ina_i[63:32] ? ina_i[31:0] : 32'h7fc0_0000;
  assign inb = &inb_i[63:32] ? inb_i[31:0] : 32'h7fc0_0000;

  always_comb begin
    case (funct3_i)
      3'b000:  result_sign = inb[31];
      3'b001:  result_sign = !inb[31];
      3'b010:  result_sign = ina[31] ^ inb[31];
      default: result_sign = 1'b0;
    endcase
  end

  assign ina_nan = (&ina[30:23]) && (|ina[22:0]);
  assign inb_nan = (&inb[30:23]) && (|inb[22:0]);
  assign ina_snan = ina_nan && !ina[22];
  assign inb_snan = inb_nan && !inb[22];
  assign both_zero = !(|ina[30:0]) && !(|inb[30:0]);
  assign equal = ina == inb || both_zero;
  assign less = both_zero ? 1'b0 :
                ina[31] != inb[31] ? ina[31] :
                ina[31] ? ina[30:0] > inb[30:0] : ina[30:0] < inb[30:0];

  always_comb begin
    result_o = {result_sign, ina[30:0]};
    flags_o  = 5'b0;
    case (funct7_i)
      7'b0010100: begin
        flags_o[4] = ina_snan || inb_snan;
        if (ina_nan && inb_nan) result_o = 32'h7fc0_0000;
        else if (ina_nan) result_o = inb;
        else if (inb_nan) result_o = ina;
        else if (both_zero) begin
          result_o = funct3_i[0] ? (ina[31] ? inb : ina) : (ina[31] ? ina : inb);
        end else begin
          result_o = (less ^ funct3_i[0]) ? ina : inb;
        end
      end
      7'b1010000: begin
        flags_o[4] = funct3_i == 3'b010 ? (ina_snan || inb_snan) : (ina_nan || inb_nan);
        if (ina_nan || inb_nan) result_o = 32'b0;
        else begin
          case (funct3_i)
            3'b000:  result_o = {31'b0, less || equal};
            3'b001:  result_o = {31'b0, less};
            3'b010:  result_o = {31'b0, equal};
            default: result_o = 32'b0;
          endcase
        end
      end
      default: ;
    endcase
  end

endmodule
