module antrv_fp_divsqrt (
    input  logic        clk_i,
    input  logic        rst_n_i,
    input  logic        start_i,
    input  logic        sqrt_i,
    input  logic [ 2:0] rounding_i,
    input  logic [63:0] ina_i,
    input  logic [63:0] inb_i,
    output logic        done_o,
    output logic [31:0] result_o,
    output logic [ 4:0] flags_o
);
  typedef enum logic [2:0] {
    IDLE,
    NORMALIZE,
    CALCULATE,
    PACK,
    PREPARE_ROUND,
    DENORMALIZE,
    ROUND,
    DONE
  } state_t;
  state_t state;
  logic [31:0] ina, inb;
  logic nan_a, nan_b, snan_a, snan_b, inf_a, inf_b, zero_a, zero_b;
  logic is_sqrt, sign;
  logic [2:0] rounding;
  logic [23:0] sig_a, sig_b;
  logic signed [10:0] exp_a, exp_b, exponent;
  logic [5:0] count;
  logic [24:0] div_remainder, div_denominator, div_difference;
  logic [26:0] quotient;
  logic [53:0] radicand;
  logic [28:0] sqrt_remainder, sqrt_step, sqrt_trial;
  logic [26:0] sqrt_root;
  logic [26:0] significand;
  logic inexact, increment;
  logic tiny;
  logic [24:0] rounded;
  logic signed [10:0] rounded_exp;
  logic [7:0] encoded_exp;
  logic overflow_to_inf;

  assign ina = &ina_i[63:32] ? ina_i[31:0] : 32'h7fc0_0000;
  assign inb = &inb_i[63:32] ? inb_i[31:0] : 32'h7fc0_0000;
  assign nan_a = (&ina[30:23]) && (|ina[22:0]);
  assign nan_b = (&inb[30:23]) && (|inb[22:0]);
  assign snan_a = nan_a && !ina[22];
  assign snan_b = nan_b && !inb[22];
  assign inf_a = (&ina[30:23]) && !(|ina[22:0]);
  assign inf_b = (&inb[30:23]) && !(|inb[22:0]);
  assign zero_a = !(|ina[30:0]);
  assign zero_b = !(|inb[30:0]);
  assign done_o = state == DONE;
  assign div_difference = div_remainder - div_denominator;
  assign sqrt_step = {sqrt_remainder[26:0], radicand[53:52]};
  assign sqrt_trial = {sqrt_root, 2'b01};
  assign inexact = |significand[2:0];

  always_comb begin
    case (rounding)
      3'b000:  increment = significand[2] && (significand[1] || significand[0] || significand[3]);
      3'b001:  increment = 1'b0;
      3'b010:  increment = sign && inexact;
      3'b011:  increment = !sign && inexact;
      3'b100:  increment = significand[2];
      default: increment = 1'b0;
    endcase
  end
  assign rounded = {1'b0, significand[26:3]} + {{24{1'b0}}, increment};
  assign rounded_exp = exponent + $signed({10'b0, rounded[24]});
  assign encoded_exp = (rounded_exp == 1 && !rounded[23] && !rounded[24]) ? 8'b0 : rounded_exp[7:0];
  assign overflow_to_inf = rounding == 3'b000 || rounding == 3'b100 ||
                           (rounding == 3'b010 && sign) || (rounding == 3'b011 && !sign);

  always_ff @(posedge clk_i or negedge rst_n_i) begin
    if (!rst_n_i) begin
      state <= IDLE;
      is_sqrt <= 1'b0;
      sign <= 1'b0;
      rounding <= 3'b0;
      sig_a <= 24'b0;
      sig_b <= 24'b0;
      exp_a <= 11'sd0;
      exp_b <= 11'sd0;
      exponent <= 11'sd0;
      count <= 6'b0;
      div_remainder <= 25'b0;
      div_denominator <= 25'b0;
      quotient <= 27'b0;
      radicand <= 54'b0;
      sqrt_remainder <= 29'b0;
      sqrt_root <= 27'b0;
      significand <= 27'b0;
      tiny <= 1'b0;
      result_o <= 32'b0;
      flags_o <= 5'b0;
    end else begin
      case (state)
        IDLE:
        if (start_i) begin
          is_sqrt <= sqrt_i;
          sign <= sqrt_i ? ina[31] : ina[31] ^ inb[31];
          rounding <= rounding_i;
          flags_o <= 5'b0;
          if (nan_a || (!sqrt_i && nan_b) ||
              (sqrt_i && ina[31] && !zero_a) ||
              (!sqrt_i && ((zero_a && zero_b) || (inf_a && inf_b)))) begin
            result_o <= 32'h7fc0_0000;
            flags_o <= {
              snan_a || (!sqrt_i && snan_b) ||
                        (sqrt_i && ina[31] && !zero_a && !nan_a) ||
                        (!sqrt_i && ((zero_a && zero_b) || (inf_a && inf_b))),
              4'b0
            };
            state <= DONE;
          end else if (sqrt_i && (zero_a || inf_a)) begin
            result_o <= ina;
            state <= DONE;
          end else if (!sqrt_i && (inf_a || zero_b)) begin
            result_o <= {ina[31] ^ inb[31], 8'hff, 23'b0};
            flags_o <= {1'b0, zero_b && !inf_a, 3'b0};
            state <= DONE;
          end else if (!sqrt_i && (zero_a || inf_b)) begin
            result_o <= {ina[31] ^ inb[31], 31'b0};
            state <= DONE;
          end else begin
            sig_a <= {ina[30:23] != 0, ina[22:0]};
            sig_b <= {inb[30:23] != 0, inb[22:0]};
            exp_a <= $signed({3'b0, ina[30:23] == 0 ? 8'd1 : ina[30:23]}) - 11'sd127;
            exp_b <= $signed({3'b0, inb[30:23] == 0 ? 8'd1 : inb[30:23]}) - 11'sd127;
            state <= NORMALIZE;
          end
        end
        NORMALIZE: begin
          if (!sig_a[23]) begin
            sig_a <= sig_a << 1;
            exp_a <= exp_a - 11'sd1;
          end else if (!is_sqrt && !sig_b[23]) begin
            sig_b <= sig_b << 1;
            exp_b <= exp_b - 11'sd1;
          end else begin
            count <= 6'd27;
            if (is_sqrt) begin
              radicand <= exp_a[0] ? {sig_a, 30'b0} : {1'b0, sig_a, 29'b0};
              exponent <= (exp_a >>> 1) + 11'sd127;
              sqrt_remainder <= 29'b0;
              sqrt_root <= 27'b0;
            end else begin
              div_denominator <= {1'b0, sig_b};
              div_remainder <= sig_a < sig_b ? {sig_a, 1'b0} : {1'b0, sig_a};
              exponent <= exp_a - exp_b + 11'sd127 - (sig_a < sig_b ? 11'sd1 : 11'sd0);
              quotient <= 27'b0;
            end
            state <= CALCULATE;
          end
        end
        CALCULATE: begin
          if (is_sqrt) begin
            radicand <= radicand << 2;
            if (sqrt_step >= sqrt_trial) begin
              sqrt_remainder <= sqrt_step - sqrt_trial;
              sqrt_root <= {sqrt_root[25:0], 1'b1};
            end else begin
              sqrt_remainder <= sqrt_step;
              sqrt_root <= {sqrt_root[25:0], 1'b0};
            end
          end else begin
            if (div_remainder >= div_denominator) begin
              div_remainder <= {div_difference[23:0], 1'b0};
              quotient <= {quotient[25:0], 1'b1};
            end else begin
              div_remainder <= {div_remainder[23:0], 1'b0};
              quotient <= {quotient[25:0], 1'b0};
            end
          end
          count <= count - 1'b1;
          if (count == 1) state <= PACK;
        end
        PACK: begin
          if (is_sqrt) significand <= {sqrt_root[26:1], sqrt_root[0] || (|sqrt_remainder)};
          else significand <= {quotient[26:1], quotient[0] || (|div_remainder)};
          state <= PREPARE_ROUND;
        end
        PREPARE_ROUND: begin
          tiny  <= exponent < 1 && (exponent < 0 || !rounded[24]);
          state <= exponent < 1 ? DENORMALIZE : ROUND;
        end
        DENORMALIZE: begin
          significand <= {1'b0, significand[26:2], significand[1] | significand[0]};
          exponent <= exponent + 11'sd1;
          if (exponent == 0) state <= ROUND;
        end
        ROUND: begin
          if (rounded_exp >= 255) begin
            result_o <= {
              sign, overflow_to_inf ? 8'hff : 8'hfe, overflow_to_inf ? 23'b0 : 23'h7f_ffff
            };
            flags_o <= 5'b00101;
          end else begin
            result_o <= {sign, encoded_exp, rounded[24] ? 23'b0 : rounded[22:0]};
            flags_o  <= {3'b0, (tiny || encoded_exp == 0) && inexact, inexact};
          end
          state <= DONE;
        end
        DONE: state <= IDLE;
        default: state <= IDLE;
      endcase
    end
  end
endmodule
