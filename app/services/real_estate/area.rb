module RealEstate
  # Egyptian land measures. 1 فدان = 24 قيراط, 1 قيراط = 24 سهم, and 1 قيراط ≈ 175.03 m², so
  # 1 فدان ≈ 4,200.72 m² and 1 سهم ≈ 7.29 m². Farm land is stored as a whole number of سهم;
  # everything else in m².
  module Area
    SAHM_PER_QIRAT = 24
    QIRAT_PER_FEDDAN = 24
    SAHM_PER_FEDDAN = SAHM_PER_QIRAT * QIRAT_PER_FEDDAN
    M2_PER_QIRAT = BigDecimal("175.03")
    M2_PER_SAHM = M2_PER_QIRAT / SAHM_PER_QIRAT

    module_function

    def sahm_to_m2(sahm) = (BigDecimal(sahm.to_s) * M2_PER_SAHM).round(2)
    def sahm_to_qirat(sahm) = BigDecimal(sahm.to_s) / SAHM_PER_QIRAT
    def sahm_to_feddan(sahm) = BigDecimal(sahm.to_s) / SAHM_PER_FEDDAN
    def m2_to_qirat(m2) = BigDecimal(m2.to_s) / M2_PER_QIRAT
    def qirat_to_m2(qirat) = (BigDecimal(qirat.to_s) * M2_PER_QIRAT).round(2)
    def m2_to_sahm(m2) = (BigDecimal(m2.to_s) / M2_PER_SAHM).round

    # The area in every unit, the stored one first: farm land as "١٢ قيراط", "٠٫٥ فدان", "٢٨٨ سهم",
    # "≈ ٢٬١٠٠ م²"; a building plot as "١٥٠ م²", "≈ ٠٫٨٦ قيراط", "≈ ٢١ سهم". A figure converted from
    # the stored unit carries "≈" when it is not exact. A فدان figure under 0.1 is left out.
    def land_display(sahm: nil, m2: nil)
      if sahm
        qirat = sahm_to_qirat(sahm)
        feddan = sahm_to_feddan(sahm)
        [ "#{Format.decimal(qirat, 2)} قيراط", (feddan >= BigDecimal("0.1") ? "#{Format.decimal(feddan, 2)} فدان" : nil),
          "#{Format.integer(sahm)} سهم", "≈ #{Format.integer(round_m2(sahm_to_m2(sahm)))} م²" ].compact
      else
        qirat = m2_to_qirat(m2)
        feddan = qirat / QIRAT_PER_FEDDAN
        [ "#{Format.decimal(m2, 2)} م²", "≈ #{Format.decimal(qirat, 2)} قيراط",
          (feddan >= BigDecimal("0.1") ? "≈ #{Format.decimal(feddan, 2)} فدان" : nil), "≈ #{Format.integer(m2_to_sahm(m2))} سهم" ].compact
      end
    end

    # A converted m² figure is rough anyway: to the nearest 10 from 1,000 m² up.
    def round_m2(m2)
      m2 >= 1000 ? (m2 / 10).round * 10 : m2.round
    end
  end
end
