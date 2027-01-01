module antrv_fp_convert (
    input  logic        clk_i,
    input  logic        rst_n_i,
    input  logic        start_i,
    input  logic        to_float_i,
    input  logic        unsigned_i,
    input  logic [ 2:0] rounding_i,
    input  logic [31:0] integer_i,
    input  logic [63:0] float_i,
    output logic        done_o,
    output logic [31:0] result_o,
    output logic [ 4:0] flags_o
);
  typedef enum logic [1:0] {
    IDLE,
    SHIFT,
    ROUND,
    DONE
  } state_t;
  state_t state;
  logic to_float;
  logic unsigned_result;
  logic [2:0] rounding;
  logic sign;
  logic [32:0] magnitude;
  logic [7:0] exponent;
  logic [5:0] shifts;
  logic shift_left;
  logic guard_bit;
  logic sticky_bit;
  logic [31:0] float_value;
  logic increment;
  logic inexact;
  logic [33:0] rounded_integer;
  logic [24:0] rounded_float;
  logic invalid_integer;

  assign float_value = &float_i[63:32] ? float_i[31:0] : 32'h7fc0_0000;
  assign done_o = state == DONE;
  assign inexact = guard_bit || sticky_bit;

  always_comb begin
    case (rounding)
      3'b000:  increment = guard_bit && (sticky_bit || magnitude[0]);
      3'b001:  increment = 1'b0;
      3'b010:  increment = sign && inexact;
      3'b011:  increment = !sign && inexact;
      3'b100:  increment = guard_bit;
      default: increment = 1'b0;
    endcase
    if (to_float && rounding == 3'b000) increment = guard_bit && (sticky_bit || magnitude[8]);
  end

  assign rounded_integer = {1'b0, magnitude} + {{33{1'b0}}, increment};
  assign rounded_float = {1'b0, magnitude[31:8]} + {{24{1'b0}}, increment};
  assign invalid_integer = unsigned_result ?
                           (rounded_integer[33:32] != 2'b00 ||
                            (sign && rounded_integer != 0)) :
                           (rounded_integer > (sign ? 34'h080000000 : 34'h07fffffff));

  always_ff @(posedge clk_i or negedge rst_n_i) begin
    if (!rst_n_i) begin
      state <= IDLE;
      to_float <= 1'b0;
      unsigned_result <= 1'b0;
      rounding <= 3'b0;
      sign <= 1'b0;
      magnitude <= 33'b0;
      exponent <= 8'b0;
      shifts <= 6'b0;
      shift_left <= 1'b0;
      guard_bit <= 1'b0;
      sticky_bit <= 1'b0;
      result_o <= 32'b0;
      flags_o <= 5'b0;
    end else begin
      unique case (state)
        IDLE:
        if (start_i) begin
          to_float <= to_float_i;
          unsigned_result <= unsigned_i;
          rounding <= rounding_i;
          sign <= to_float_i ? (!unsigned_i && integer_i[31]) : float_value[31];
          guard_bit <= 1'b0;
          sticky_bit <= 1'b0;
          flags_o <= 5'b0;
          if (to_float_i) begin
            magnitude <= {1'b0, (!unsigned_i && integer_i[31]) ? -integer_i : integer_i};
            exponent  <= 8'd158;
            if (integer_i == 0) begin
              result_o <= 32'b0;
              state <= DONE;
            end else state <= SHIFT;
          end else if (&float_value[30:23] || float_value[30:23] > 8'd158) begin
            result_o <= (float_value[31] && !((&float_value[30:23]) && (|float_value[22:0]))) ?
                        (unsigned_i ? 32'b0 : 32'h8000_0000) :
                        (unsigned_i ? 32'hffff_ffff : 32'h7fff_ffff);
            flags_o <= 5'b10000;
            state <= DONE;
          end else if (float_value[30:23] < 8'd127) begin
            magnitude <= 33'b0;
            guard_bit <= float_value[30:23] == 8'd126;
            sticky_bit <= float_value[30:23] == 8'd126 ? |float_value[22:0] : |float_value[30:0];
            state <= ROUND;
          end else begin
            magnitude <= {9'b0, 1'b1, float_value[22:0]};
            shift_left <= float_value[30:23] > 8'd150;
            shifts <= float_value[30:23] > 8'd150 ?
                      6'(float_value[30:23] - 8'd150) :
                      6'(8'd150 - float_value[30:23]);
            state <= float_value[30:23] == 8'd150 ? ROUND : SHIFT;
          end
        end
        SHIFT: begin
          if (to_float) begin
            if (!magnitude[31]) begin
              magnitude <= magnitude << 1;
              exponent  <= exponent - 1'b1;
            end else begin
              guard_bit <= magnitude[7];
              sticky_bit <= |magnitude[6:0];
              state <= ROUND;
            end
          end else begin
            if (shift_left) magnitude <= magnitude << 1;
            else begin
              magnitude  <= magnitude >> 1;
              guard_bit  <= magnitude[0];
              sticky_bit <= sticky_bit || guard_bit;
            end
            shifts <= shifts - 1'b1;
            if (shifts == 1) state <= ROUND;
          end
        end
        ROUND: begin
          if (to_float) begin
            result_o <= {
              sign,
              exponent + {7'b0, rounded_float[24]},
              rounded_float[24] ? 23'b0 : rounded_float[22:0]
            };
            flags_o <= {4'b0, inexact};
          end else if (invalid_integer) begin
            result_o <= sign ? (unsigned_result ? 32'b0 : 32'h8000_0000) :
                        (unsigned_result ? 32'hffff_ffff : 32'h7fff_ffff);
            flags_o <= 5'b10000;
          end else begin
            result_o <= sign ? -rounded_integer[31:0] : rounded_integer[31:0];
            flags_o  <= {4'b0, inexact};
          end
          state <= DONE;
        end
        DONE: state <= IDLE;
      endcase
    end
  end
endmodule
