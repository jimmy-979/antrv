module antrv_fp_mul (
    input  logic        clk_i,
    input  logic        rst_n_i,
    input  logic        start_i,
    input  logic        fused_i,
    input  logic        negate_product_i,
    input  logic        negate_addend_i,
    input  logic [ 2:0] rounding_i,
    input  logic [63:0] ina_i,
    input  logic [63:0] inb_i,
    input  logic [63:0] inc_i,
    output logic        done_o,
    output logic [31:0] result_o,
    output logic [ 4:0] flags_o
);
  typedef enum logic [3:0] {
    IDLE,
    NORMALIZE,
    MULTIPLY,
    PACK,
    FUSED_ALIGN,
    FUSED_ADD,
    FUSED_NORMALIZE,
    FUSED_PACK,
    PREPARE_ROUND,
    DENORMALIZE,
    ROUND,
    DONE
  } state_t;
  state_t state;
  logic [31:0] ina, inb, inc;
  logic nan_a, nan_b, nan_c, snan_a, snan_b, snan_c, inf_a, inf_b, inf_c;
  logic zero_a, zero_b, zero_c, product_sign, addend_sign, invalid_product;
  logic sign, fused, c_sign, c_zero;
  logic [2:0] rounding;
  logic [23:0] sig_a, sig_b, sig_c, multiplier;
  logic [47:0] multiplicand, product;
  logic [5:0] count;
  logic signed [10:0] exponent, exp_c, product_exp;
  logic [26:0] significand;
  logic [50:0] product_sig, addend_sig, fused_large, fused_small;
  logic [51:0] fused_sum;
  logic [10:0] distance;
  logic product_larger, fused_subtract;
  logic inexact, increment;
  logic tiny;
  logic [24:0] rounded;
  logic signed [10:0] rounded_exp;
  logic [7:0] encoded_exp;
  logic overflow_to_inf;

  assign ina = &ina_i[63:32] ? ina_i[31:0] : 32'h7fc0_0000;
  assign inb = &inb_i[63:32] ? inb_i[31:0] : 32'h7fc0_0000;
  assign inc = &inc_i[63:32] ? inc_i[31:0] : 32'h7fc0_0000;
  assign nan_a = (&ina[30:23]) && (|ina[22:0]);
  assign nan_b = (&inb[30:23]) && (|inb[22:0]);
  assign nan_c = (&inc[30:23]) && (|inc[22:0]);
  assign snan_a = nan_a && !ina[22];
  assign snan_b = nan_b && !inb[22];
  assign snan_c = nan_c && !inc[22];
  assign inf_a = (&ina[30:23]) && !(|ina[22:0]);
  assign inf_b = (&inb[30:23]) && !(|inb[22:0]);
  assign inf_c = (&inc[30:23]) && !(|inc[22:0]);
  assign zero_a = !(|ina[30:0]);
  assign zero_b = !(|inb[30:0]);
  assign zero_c = !(|inc[30:0]);
  assign product_sign = ina[31] ^ inb[31] ^ (fused_i && negate_product_i);
  assign addend_sign = inc[31] ^ negate_addend_i;
  assign invalid_product = (inf_a && zero_b) || (inf_b && zero_a);
  assign product_exp = exponent + $signed({10'b0, product[47]});
  assign product_sig = product[47] ? {product, 3'b0} : {product[46:0], 4'b0};
  assign addend_sig = {sig_c, 27'b0};
  assign product_larger = c_zero || product_exp > exp_c ||
                          (product_exp == exp_c && product_sig >= addend_sig);
  assign fused_sum = fused_subtract ? {1'b0, fused_large} - {1'b0, fused_small} :
                                      {1'b0, fused_large} + {1'b0, fused_small};
  assign done_o = state == DONE;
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
      sign <= 1'b0;
      fused <= 1'b0;
      c_sign <= 1'b0;
      c_zero <= 1'b0;
      rounding <= 3'b0;
      sig_a <= 24'b0;
      sig_b <= 24'b0;
      sig_c <= 24'b0;
      multiplier <= 24'b0;
      multiplicand <= 48'b0;
      product <= 48'b0;
      count <= 6'b0;
      exponent <= 11'sd0;
      exp_c <= 11'sd0;
      fused_large <= 51'b0;
      fused_small <= 51'b0;
      distance <= 11'b0;
      fused_subtract <= 1'b0;
      significand <= 27'b0;
      tiny <= 1'b0;
      result_o <= 32'b0;
      flags_o <= 5'b0;
    end else begin
      case (state)
        IDLE:
        if (start_i) begin
          sign <= product_sign;
          fused <= fused_i;
          c_sign <= addend_sign;
          c_zero <= zero_c;
          rounding <= rounding_i;
          flags_o <= 5'b0;
          if (nan_a || nan_b || (fused_i && nan_c) || invalid_product ||
              (fused_i && (inf_a || inf_b) && inf_c && product_sign != addend_sign)) begin
            result_o <= 32'h7fc0_0000;
            flags_o <= {
              snan_a || snan_b || (fused_i && snan_c) || invalid_product ||
                        (fused_i && (inf_a || inf_b) && inf_c &&
                         !nan_a && !nan_b && product_sign != addend_sign),
              4'b0
            };
            state <= DONE;
          end else if (inf_a || inf_b) begin
            result_o <= {product_sign, 8'hff, 23'b0};
            state <= DONE;
          end else if (fused_i && inf_c) begin
            result_o <= {addend_sign, 8'hff, 23'b0};
            state <= DONE;
          end else if (zero_a || zero_b) begin
            if (fused_i && !zero_c) result_o <= {addend_sign, inc[30:0]};
            else if (fused_i && product_sign != addend_sign)
              result_o <= {rounding_i == 3'b010, 31'b0};
            else result_o <= {product_sign, 31'b0};
            state <= DONE;
          end else begin
            sig_a <= {ina[30:23] != 0, ina[22:0]};
            sig_b <= {inb[30:23] != 0, inb[22:0]};
            sig_c <= {inc[30:23] != 0, inc[22:0]};
            exp_c <= $signed({3'b0, inc[30:23] == 0 ? 8'd1 : inc[30:23]});
            exponent <= $signed(
                {3'b0, ina[30:23] == 0 ? 8'd1 : ina[30:23]}
            ) + $signed(
                {3'b0, inb[30:23] == 0 ? 8'd1 : inb[30:23]}
            ) - 11'sd127;
            state <= NORMALIZE;
          end
        end
        NORMALIZE: begin
          if (!sig_a[23]) begin
            sig_a <= sig_a << 1;
            exponent <= exponent - 11'sd1;
          end else if (!sig_b[23]) begin
            sig_b <= sig_b << 1;
            exponent <= exponent - 11'sd1;
          end else if (fused && !c_zero && !sig_c[23]) begin
            sig_c <= sig_c << 1;
            exp_c <= exp_c - 11'sd1;
          end else begin
            multiplier <= sig_b;
            multiplicand <= {24'b0, sig_a};
            product <= 48'b0;
            count <= 6'd24;
            state <= MULTIPLY;
          end
        end
        MULTIPLY: begin
          if (multiplier[0]) product <= product + multiplicand;
          multiplicand <= multiplicand << 1;
          multiplier <= multiplier >> 1;
          count <= count - 1'b1;
          if (count == 1) state <= PACK;
        end
        PACK: begin
          if (fused) begin
            fused_large <= product_larger ? product_sig : addend_sig;
            fused_small <= product_larger ? addend_sig : product_sig;
            sign <= product_larger ? sign : c_sign;
            fused_subtract <= sign != c_sign;
            exponent <= product_larger ? product_exp : exp_c;
            distance <= c_zero ? 11'b0 :
                        product_larger ? 11'(product_exp - exp_c) : 11'(exp_c - product_exp);
            state <= c_zero || product_exp == exp_c ? FUSED_ADD : FUSED_ALIGN;
          end else if (product[47]) begin
            significand <= {product[47:24], product[23], product[22], |product[21:0]};
            exponent <= exponent + 11'sd1;
            state <= PREPARE_ROUND;
          end else begin
            significand <= {product[46:23], product[22], product[21], |product[20:0]};
            state <= PREPARE_ROUND;
          end
        end
        FUSED_ALIGN: begin
          fused_small <= {1'b0, fused_small[50:2], fused_small[1] | fused_small[0]};
          distance <= distance - 1'b1;
          if (distance == 1) state <= FUSED_ADD;
        end
        FUSED_ADD: begin
          if (fused_sum == 0) begin
            result_o <= {fused_subtract ? rounding == 3'b010 : sign, 31'b0};
            state <= DONE;
          end else if (fused_sum[51]) begin
            fused_large <= {fused_sum[51:2], fused_sum[1] | fused_sum[0]};
            exponent <= exponent + 11'sd1;
            state <= FUSED_PACK;
          end else begin
            fused_large <= fused_sum[50:0];
            state <= FUSED_NORMALIZE;
          end
        end
        FUSED_NORMALIZE: begin
          if (!fused_large[50]) begin
            fused_large <= fused_large << 1;
            exponent <= exponent - 11'sd1;
          end else state <= FUSED_PACK;
        end
        FUSED_PACK: begin
          significand <= {fused_large[50:25], |fused_large[24:0]};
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
