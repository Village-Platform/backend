# Posts one SlackActivity message. Retried a few times on network errors and non-2xx answers, then
# dropped: these messages are a convenience, not an audit trail.
class SlackActivityJob < ApplicationJob
  queue_as :default

  retry_on SlackActivity::DeliveryError, Net::OpenTimeout, Net::ReadTimeout, SocketError,
           Errno::ECONNREFUSED, Errno::ECONNRESET, OpenSSL::SSL::SSLError,
           wait: :polynomially_longer, attempts: 5

  def perform(event, user_id, surface, method = nil)
    return unless SlackActivity.enabled?

    user = User.find_by(id: user_id)
    return unless user

    SlackActivity.post(SlackActivity.text_for(event, user, surface:, method:))
  end
end
