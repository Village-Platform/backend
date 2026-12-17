# Checks the signature on the order events DorfSys posts us (docs/food-ordering.md, "Status updates"):
#
#   X-Dorfsys-Signature: t=<unix seconds>,v1=<hex HMAC-SHA256 of "<t>.<body>" with DORFSYS_WEBHOOK_SECRET>
#
# A missing secret refuses everything. The timestamp must be within TOLERANCE of our clock, so a
# captured request cannot be replayed later; within it, the event id dedupes a replay.
class DorfsysWebhook
  HEADER = "X-Dorfsys-Signature".freeze
  TOLERANCE = 5.minutes

  def self.verified?(header, body, now: Time.current)
    secret = ENV["DORFSYS_WEBHOOK_SECRET"].to_s
    return false if secret.empty?

    parts = header.to_s.split(",").to_h { |part| part.strip.split("=", 2).values_at(0, 1) }
    timestamp, signature = parts["t"], parts["v1"].to_s
    return false unless timestamp&.match?(/\A\d{1,12}\z/)
    return false if (now.to_i - timestamp.to_i).abs > TOLERANCE

    expected = OpenSSL::HMAC.hexdigest("SHA256", secret, "#{timestamp}.#{body}")
    ActiveSupport::SecurityUtils.secure_compare(expected, signature)
  end
end
