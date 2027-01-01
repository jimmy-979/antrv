module antrv_fp_add (
    input  logic        clk_i,
    input  logic        rst_n_i,
    input  logic        start_i,
    input  logic        subtract_i,
    input  logic [ 2:0] rounding_i,
    input  logic [63:0] ina_i,
    input  logic [63:0] inb_i,
    output logic        done_o,
    output logic [31:0] result_o,
    output logic [ 4:0] flags_o
);
  typedef enum logic [2:0] {
    IDLE,
    ALIGN,
    ADD,
    NORMALIZE,
    ROUND,
    DONE
  } state_t;
  state_t state;
  logic [31:0] ina, inb;
  logic [7:0] exp_a, exp_b;
  logic [23:0] sig_a, sig_b;
  logic sign_a, sign_b;
  logic nan_a, nan_b, snan_a, snan_b, inf_a, inf_b;
  logic a_larger;
  logic [26:0] large_sig, small_sig;
  logic [7:0] exponent, distance;
  logic sign, subtract;
  logic [ 2:0] rounding;
  logic [27:0] sum;
  logic inexact, increment;
  logic [24:0] rounded;
  logic [8:0] rounded_exp;
  logic [7:0] encoded_exp;
  logic overflow_to_inf;

  assign ina = &ina_i[63:32] ? ina_i[31:0] : 32'h7fc0_0000;
  assign inb = &inb_i[63:32] ? inb_i[31:0] : 32'h7fc0_0000;
  assign sign_a = ina[31];
  assign sign_b = inb[31] ^ subtract_i;
  assign nan_a = (&ina[30:23]) && (|ina[22:0]);
  assign nan_b = (&inb[30:23]) && (|inb[22:0]);
  assign snan_a = nan_a && !ina[22];
  assign snan_b = nan_b && !inb[22];
  assign inf_a = (&ina[30:23]) && !(|ina[22:0]);
  assign inf_b = (&inb[30:23]) && !(|inb[22:0]);
  assign exp_a = ina[30:23] == 0 ? 8'd1 : ina[30:23];
  assign exp_b = inb[30:23] == 0 ? 8'd1 : inb[30:23];
  assign sig_a = {ina[30:23] != 0, ina[22:0]};
  assign sig_b = {inb[30:23] != 0, inb[22:0]};
  assign a_larger = exp_a > exp_b || (exp_a == exp_b && sig_a >= sig_b);
  assign done_o = state == DONE;
  assign sum = subtract ? {1'b0, large_sig} - {1'b0, small_sig} :
                          {1'b0, large_sig} + {1'b0, small_sig};
  assign inexact = |large_sig[2:0];

  always_comb begin
    case (rounding)
      3'b000:  increment = large_sig[2] && (large_sig[1] || large_sig[0] || large_sig[3]);
      3'b001:  increment = 1'b0;
      3'b010:  increment = sign && inexact;
      3'b011:  increment = !sign && inexact;
      3'b100:  increment = large_sig[2];
      default: increment = 1'b0;
    endcase
  end
  assign rounded = {1'b0, large_sig[26:3]} + {{24{1'b0}}, increment};
  assign rounded_exp = {1'b0, exponent} + {8'b0, rounded[24]};
  assign encoded_exp = (rounded_exp == 1 && !rounded[23] && !rounded[24]) ? 8'b0 : rounded_exp[7:0];
  assign overflow_to_inf = rounding == 3'b000 || rounding == 3'b100 ||
                           (rounding == 3'b010 && sign) || (rounding == 3'b011 && !sign);

  always_ff @(posedge clk_i or negedge rst_n_i) begin
    if (!rst_n_i) begin
      state <= IDLE;
      large_sig <= 27'b0;
      small_sig <= 27'b0;
      exponent <= 8'b0;
      distance <= 8'b0;
      sign <= 1'b0;
      subtract <= 1'b0;
      rounding <= 3'b0;
      result_o <= 32'b0;
      flags_o <= 5'b0;
    end else begin
      case (state)
        IDLE:
        if (start_i) begin
          rounding <= rounding_i;
          flags_o  <= 5'b0;
          if (nan_a || nan_b || (inf_a && inf_b && sign_a != sign_b)) begin
            result_o <= 32'h7fc0_0000;
            flags_o <= {snan_a || snan_b || (inf_a && inf_b && sign_a != sign_b), 4'b0};
            state <= DONE;
          end else if (inf_a || inf_b) begin
            result_o <= {inf_a ? sign_a : sign_b, 8'hff, 23'b0};
            state <= DONE;
          end else begin
            large_sig <= {a_larger ? sig_a : sig_b, 3'b0};
            small_sig <= {a_larger ? sig_b : sig_a, 3'b0};
            exponent <= a_larger ? exp_a : exp_b;
            distance <= a_larger ? exp_a - exp_b : exp_b - exp_a;
            sign <= a_larger ? sign_a : sign_b;
            subtract <= sign_a != sign_b;
            state <= exp_a == exp_b ? ADD : ALIGN;
          end
        end
        ALIGN: begin
          small_sig <= {1'b0, small_sig[26:2], small_sig[1] | small_sig[0]};
          distance  <= distance - 1'b1;
          if (distance == 1) state <= ADD;
        end
        ADD: begin
          if (sum == 0) begin
            result_o <= {subtract ? (rounding == 3'b010) : sign, 31'b0};
            state <= DONE;
          end else if (sum[27]) begin
            large_sig <= {sum[27:2], sum[1] | sum[0]};
            exponent <= exponent + 1'b1;
            state <= ROUND;
          end else begin
            large_sig <= sum[26:0];
            state <= NORMALIZE;
          end
        end
        NORMALIZE: begin
          if (!large_sig[26] && exponent > 1) begin
            large_sig <= large_sig << 1;
            exponent  <= exponent - 1'b1;
          end else state <= ROUND;
        end
        ROUND: begin
          if (rounded_exp >= 255) begin
            result_o <= {
              sign, overflow_to_inf ? 8'hff : 8'hfe, overflow_to_inf ? 23'b0 : 23'h7f_ffff
            };
            flags_o <= 5'b00101;
          end else begin
            result_o <= {sign, encoded_exp, rounded[24] ? 23'b0 : rounded[22:0]};
            flags_o  <= {3'b0, encoded_exp == 0 && inexact, inexact};
          end
          state <= DONE;
        end
        DONE: state <= IDLE;
        default: state <= IDLE;
      endcase
    end
  end
endmodule
