# Posts one SlackActivity message to its channel. Retried a few times on network errors and non-2xx
# answers, then dropped: these messages are a convenience, not an audit trail.
class SlackActivityJob < ApplicationJob
  queue_as :default

  retry_on SlackActivity::DeliveryError, Net::OpenTimeout, Net::ReadTimeout, SocketError,
           Errno::ECONNREFUSED, Errno::ECONNRESET, OpenSSL::SSL::SSLError,
           wait: :polynomially_longer, attempts: 5

  def perform(text, channel = "activity")
    return unless SlackActivity.enabled?(channel)

    SlackActivity.post(text, channel:)
  end
end
