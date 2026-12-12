# Small helpers for Arabic text shared by search, prices and opening hours.
module ArabicText
  # Spellings people mix up, folded the same way on both sides of a search: alef forms to a bare
  # alef, teh marbuta to heh, alef maksura to yeh; diacritics and tatweel are dropped.
  FOLD_FROM = "أإآٱةى".freeze
  FOLD_TO = "ااااهي".freeze
  DROP = "ًٌٍَُِّْـ".freeze

  module_function

  def fold(text)
    text.to_s.downcase.tr(FOLD_FROM, FOLD_TO).delete(DROP).squish
  end

  # The same folding in SQL, around an expression. translate() drops the characters it has no
  # replacement for. An index on this expression must spell it the same way.
  def sql_fold(expression)
    "translate(lower(#{expression}), '#{FOLD_FROM}#{DROP}'::text, '#{FOLD_TO}'::text)"
  end

  # Latin digits to Arabic-Indic ones: 12 -> "١٢".
  def digits(value)
    value.to_s.tr("0123456789", "٠١٢٣٤٥٦٧٨٩")
  end

  # Arabic-Indic and Persian digits to Latin ones, for parsing what people type.
  def latin_digits(text)
    text.to_s.tr("٠١٢٣٤٥٦٧٨٩۰۱۲۳۴۵۶۷۸۹", "01234567890123456789")
  end
end
