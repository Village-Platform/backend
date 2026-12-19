module RealEstate
  # Numbers the way the apps print them: Arabic-Indic digits, "٬" between thousands, "٫" for the
  # decimal point, and no trailing zeros ("٠٫٥", not "٠٫٥٠").
  module Format
    module_function

    def integer(value) = ArabicText.digits(value.to_i.to_fs(:delimited, delimiter: "٬"))

    def decimal(value, places)
      # round(0) answers an Integer, so go back to BigDecimal for the split below.
      rounded = BigDecimal(BigDecimal(value.to_s).round(places).to_s)
      whole, fraction = rounded.to_s("F").split(".")
      fraction = fraction.to_s.sub(/0+\z/, "")
      text = integer(whole.to_i)
      text = "-#{text}" if rounded.negative? && whole.to_i.zero?
      fraction.empty? ? text : "#{text}٫#{ArabicText.digits(fraction)}"
    end

    # "٤٥٠٬٠٠٠ ج", or "٣٫٦ مليون" from a million up (to two decimals).
    def money(amount)
      return "#{decimal(BigDecimal(amount.to_s) / 1_000_000, 2)} مليون" if amount >= 1_000_000

      "#{integer(amount)} ج"
    end
  end
end
