# One spelling per phone number, so the same number typed three ways is stored once:
# "+20 10 1234 5678", "0020-1012345678", "201012345678" and "٠١٠١٢٣٤٥٦٧٨" all become "01012345678".
# Egyptian numbers (mobile or landline) are kept in the local form people type and search for:
# "0" plus the national number. Foreign numbers keep a "+" and their digits ("0044…" -> "+44…").
# Anything else (a short hotline such as 19999) keeps its digits.
module PhoneNumber
  EGYPT = "20".freeze
  # National significant numbers: 10 digits for mobiles (1x xxxx xxxx), 9 for landlines (Cairo
  # 2 + 8 digits, elsewhere a 2-digit area code + 7 digits).
  NATIONAL_LENGTHS = [ 9, 10 ].freeze

  module_function

  def normalize(value)
    text = ArabicText.latin_digits(value).strip
    international = text.start_with?("+")
    digits = text.gsub(/\D/, "")
    return nil if digits.empty?

    if international || digits.start_with?("00")
      digits = digits.delete_prefix("00") unless international
      return "+#{digits}" unless digits.start_with?(EGYPT)

      local(digits.delete_prefix(EGYPT))
    elsif digits.start_with?(EGYPT) && NATIONAL_LENGTHS.include?(digits.length - EGYPT.length)
      local(digits.delete_prefix(EGYPT))
    else
      digits
    end
  end

  # "+20 010…" happens too: the trunk 0 is already there.
  def local(national) = national.start_with?("0") ? national : "0#{national}"
end
