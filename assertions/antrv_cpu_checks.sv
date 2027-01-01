module antrv_cpu_checks #(
    parameter bit ENA_ZICSR = 1'b1,
    parameter bit ENA_F     = 1'b1
) ();

  if (ENA_F && !ENA_ZICSR) begin : gen_invalid_f_config
    initial $fatal(1, "ENA_F requires ENA_ZICSR");
  end

endmodule

bind antrv_cpu antrv_cpu_checks #(
    .ENA_ZICSR(ENA_ZICSR),
    .ENA_F    (ENA_F)
) inst_antrv_cpu_checks ();
