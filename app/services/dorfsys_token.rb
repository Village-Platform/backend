# Short-lived tokens that vouch for a signed-in user to DorfSys, which the Android app calls directly
# to order food (docs/food-ordering.md). DorfSys verifies them with our public key, so the two systems
# share no secret: a leaked DorfSys config cannot mint tokens.
#
# The key is an ES256 (P-256) private key in DORFSYS_TOKEN_PRIVATE_KEY (PEM) with its id in
# DORFSYS_TOKEN_KEY_ID; `bin/rails dorfsys:token_key` makes a pair. Rotate by giving DorfSys the new
# public key beside the old one (AGHOUR_TOKEN_PUBLIC_KEYS is keyed by kid), then switching ours.
class DorfsysToken
  ALGORITHM = "ES256".freeze
  ISSUER = "aghour".freeze
  AUDIENCE = "dorfsys".freeze
  TTL = 15.minutes

  Issued = Data.define(:token, :expires_at)

  def self.configured?
    private_key_pem.present? && key_id.present?
  end

  def self.issue(user, now: Time.current)
    expires_at = now + TTL
    payload = {
      iss: ISSUER, aud: AUDIENCE, sub: user.id.to_s, name: user.name, phone: user.phone,
      iat: now.to_i, exp: expires_at.to_i, jti: SecureRandom.uuid
    }
    Issued.new(token: JWT.encode(payload, private_key, ALGORITHM, { kid: key_id }), expires_at:)
  end

  # The PEM to give DorfSys for this key.
  def self.public_key_pem
    private_key.public_to_pem
  end

  def self.private_key
    OpenSSL::PKey::EC.new(private_key_pem)
  end

  def self.key_id = ENV["DORFSYS_TOKEN_KEY_ID"].presence

  # A .env file holds one line per value, so "\n" written out stands for a line break there.
  def self.private_key_pem = ENV["DORFSYS_TOKEN_PRIVATE_KEY"].presence&.gsub("\\n", "\n")
end
