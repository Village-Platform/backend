# Instant Slack messages from the app, through incoming webhooks:
#   #activity            SLACK_ACTIVITY_WEBHOOK_URL            sign-ups, sign-ins, submissions, reviews, campaigns, …
#   #dorfsys-activities  SLACK_DORFSYS_ACTIVITIES_WEBHOOK_URL  the same activity messages, as #activity
#   #alerts              SLACK_ALERTS_WEBHOOK_URL              security events (also where Grafana's alerts go)
# Activity messages (channel "activity") go to every activity channel that is set up; alerts go to
# #alerts only. A channel whose variable is unset is off (development, test, older deployments).
#
# Callers build the text when the event happens and call say after the save; SlackActivityJob does
# the HTTP, so a slow or failing Slack never delays or breaks a request. Messages name people by name
# and role, with at most the phone's last four digits: the channels are open to the whole workspace.
# APP_URL (e.g. https://aghour.dorfsys.com) adds dashboard links.
module SlackActivity
  class DeliveryError < StandardError; end

  WEBHOOKS = {
    "activity" => "SLACK_ACTIVITY_WEBHOOK_URL",
    "dorfsys_activities" => "SLACK_DORFSYS_ACTIVITIES_WEBHOOK_URL",
    "alerts" => "SLACK_ALERTS_WEBHOOK_URL"
  }.freeze
  # The channels an activity message is posted to, one webhook each.
  ACTIVITY_CHANNELS = %w[ activity dorfsys_activities ].freeze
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

  def webhook_url(channel = "activity") = ENV[WEBHOOKS.fetch(channel.to_s)].presence

  def enabled?(channel = "activity") = webhook_url(channel).present?

  # Never raises: called from controllers, services and jobs whose work must not depend on Slack.
  def say(text, channel: "activity")
    targets = channel.to_s == "activity" ? ACTIVITY_CHANNELS : [ channel.to_s ]
    targets.each { |target| enqueue(text, target) }
  end

  def enqueue(text, channel)
    return unless enabled?(channel)

    SlackActivityJob.perform_later(text, channel)
  rescue StandardError => e
    Rails.logger.error("[SlackActivity] not enqueued (#{channel}): #{e.class}: #{e.message}")
  end

  # For events that can repeat in bursts (rate limiting): one message per key per window. The cache
  # is per process, which is one web pod here; a second pod would at most double the message.
  def say_once(key, text, channel: "activity", within: 10.minutes)
    return unless enabled?(channel)
    return unless Rails.cache.write("slack_activity:#{key}", true, unless_exist: true, expires_in: within)

    say(text, channel:)
  end

  # --- messages ----------------------------------------------------------------------------------

  def registered(user)
    say("🆕 New account: #{who(user)} registered in the app")
  end

  def signed_in(user, surface:, method: "success")
    say("🔑 #{who(user)} signed in to #{SURFACES.fetch(surface, surface)} with #{METHODS.fetch(method.to_s, method.to_s)}")
    if method.to_s == "recovery_code_used"
      say("⚠️ #{who(user)} signed in to the dashboard with a recovery code (#{RecoveryCode.remaining(user)} left). " \
          "If that was not them, reset their authenticator.", channel: "alerts")
    end
  end

  def subscription_requested(subscription)
    say("💳 #{who(subscription.user)} requested *#{escape(subscription.subscription_plan.name)}*, paid by " \
        "#{subscription.payment_method.to_s.humanize}#{screenshot_note(subscription)}. Waiting for review#{link("admin/subscriptions/#{subscription.id}")}")
  end

  def submitted(record, kind:, author:, name:)
    path = "admin/#{{ "firm" => "firms", "listing" => "listings" }.fetch(kind, "articles")}/#{record.id}"
    say("📝 #{who(author)} submitted the #{kind} *#{escape(name)}* for review#{link(path)}")
  end

  def reviewed(kind:, name:, outcome:, reviewer:, owner: nil, reason: nil)
    icon = outcome.to_s == "approved" ? "✅" : "❌"
    whose = owner ? " (#{who(owner)})" : ""
    because = reason.present? ? ": #{escape(reason.to_s.truncate(200))}" : ""
    say("#{icon} #{who(reviewer)} #{outcome} the #{kind} *#{escape(name)}*#{whose}#{because}")
  end

  def campaign_finished(campaign)
    case campaign.status.to_s
    when "sent" then say("📣 Push campaign *#{escape(campaign.title)}* sent to #{campaign.recipients_count} inbox(es)#{link("admin/notification_campaigns/#{campaign.id}")}")
    when "failed" then say("📣❌ Push campaign *#{escape(campaign.title)}* failed: #{escape(campaign.last_error.to_s.truncate(200))}#{link("admin/notification_campaigns/#{campaign.id}")}", channel: "alerts")
    end
  end

  def reminders_sent(count)
    say("⏰ Daily subscription reminders: #{count} sent")
  end

  def listings_expired(expired:, reminded:)
    say("🛒 Daily marketplace run: #{expired} listing(s) expired, #{reminded} expiry reminder(s) sent")
  end

  def account_deleted(role)
    say("🗑️ A #{role} account was deleted by its owner")
  end

  # Every attempt on a locked authenticator answers :locked again; say it once an hour.
  def mfa_locked(user)
    say_once("mfa_locked:#{user.id}", "🔒 #{who(user)}'s authenticator is locked after too many wrong codes. " \
             "Someone may be guessing.", channel: "alerts", within: 1.hour)
  end

  def admin_rate_limited(step, phone)
    tail = phone.present? ? " for ****#{phone.to_s.gsub(/\D/, "").last(4)}" : ""
    say_once("rate_limited:#{step}:#{phone}", "🚫 Dashboard #{step} rate-limited#{tail}. Someone may be guessing.", channel: "alerts")
  end

  # --- delivery ----------------------------------------------------------------------------------

  def post(text, channel: "activity")
    uri = URI(webhook_url(channel))
    response = Net::HTTP.start(uri.host, uri.port, use_ssl: uri.scheme == "https",
                               open_timeout: TIMEOUT, read_timeout: TIMEOUT) do |http|
      http.post(uri.request_uri, { text: }.to_json, "Content-Type" => "application/json")
    end
    raise DeliveryError, "Slack answered #{response.code}: #{response.body.to_s.first(200)}" unless response.is_a?(Net::HTTPSuccess)
  end

  # --- helpers -----------------------------------------------------------------------------------

  def who(user) = user ? "*#{escape(user.name)}* (#{user.role}, ****#{user.phone.to_s.last(4)})" : "a deleted user"

  def screenshot_note(subscription) = subscription.payment_screenshot.attached? ? ", screenshot attached" : ""

  def link(path)
    base = ENV["APP_URL"].presence
    base ? " · <#{base.chomp("/")}/#{path}|open>" : ""
  end

  # Slack reads <…> as links and mentions (<!channel>); user text must never ping anyone.
  def escape(text) = text.to_s.gsub("&", "&amp;").gsub("<", "&lt;").gsub(">", "&gt;")
end
