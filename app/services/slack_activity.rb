# One Slack message per sign-up and per completed sign-in, in #activity, through an incoming webhook
# (SLACK_ACTIVITY_WEBHOOK_URL). Off when that is unset (development, test, older deployments).
#
# Controllers call notify after the record is saved; SlackActivityJob does the HTTP, so a slow or
# failing Slack never delays or breaks a sign-in. The message carries the name, role, which door and
# how, and only the last four digits of the phone: the channel is open to the whole workspace.
module SlackActivity
  class DeliveryError < StandardError; end

  SURFACES = { "api" => "the app", "admin" => "the dashboard" }.freeze
  # Admin sign-in results (the logins metric's names) as the message words them.
  METHODS = {
    "success" => "password",
    "mfa_success" => "password + authenticator",
    "recovery_code_used" => "password + recovery code ⚠️",
    "mfa_enrolled" => "password + new authenticator"
  }.freeze
  TIMEOUT = 5 # seconds, each for connect and read

  module_function

  def webhook_url = ENV["SLACK_ACTIVITY_WEBHOOK_URL"].presence

  def enabled? = webhook_url.present?

  def registered(user)
    enqueue("registered", user, surface: "api")
  end

  def signed_in(user, surface:, method: "success")
    enqueue("signed_in", user, surface:, method:)
  end

  def enqueue(event, user, surface:, method: nil)
    return unless enabled?

    SlackActivityJob.perform_later(event, user.id, surface, method)
  end

  def text_for(event, user, surface:, method: nil)
    who = "*#{escape(user.name)}* (#{user.role}, ****#{user.phone.to_s.last(4)})"
    door = SURFACES.fetch(surface, surface)
    case event
    when "registered" then "🆕 New account: #{who} registered in #{door}"
    when "signed_in" then "🔑 #{who} signed in to #{door} with #{METHODS.fetch(method.to_s, method.to_s)}"
    else raise ArgumentError, "unknown event #{event.inspect}"
    end
  end

  def post(text)
    uri = URI(webhook_url)
    response = Net::HTTP.start(uri.host, uri.port, use_ssl: uri.scheme == "https",
                               open_timeout: TIMEOUT, read_timeout: TIMEOUT) do |http|
      http.post(uri.request_uri, { text: }.to_json, "Content-Type" => "application/json")
    end
    raise DeliveryError, "Slack answered #{response.code}: #{response.body.to_s.first(200)}" unless response.is_a?(Net::HTTPSuccess)
  end

  # Slack reads <…> as links and mentions (<!channel>); a name must never ping anyone.
  def escape(text) = text.to_s.gsub("&", "&amp;").gsub("<", "&lt;").gsub(">", "&gt;")
end
