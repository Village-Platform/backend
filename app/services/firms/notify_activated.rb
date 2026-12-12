module Firms
  # Tells a firm's owner it went live after a save that changed its status to active (a dashboard or
  # API edit by a super admin). Reviews have their own notice (Firms::Review). Call after the commit:
  # a failed notification never undoes the save. Skips the owner's own edits.
  module NotifyActivated
    module_function

    def call(firm:, editor: nil)
      return unless firm.saved_change_to_status? && firm.active?
      return if editor && firm.owner_id == editor.id

      Notifier.notify(
        user: firm.owner,
        kind: :firm_approved,
        dedupe_key: "firm:#{firm.id}:firm_approved:#{firm.updated_at.to_i}",
        data: { firm_id: firm.id },
        destination: Notifications::Destination.new(screen: "firm", id: firm.id),
        name: firm.name
      )
    rescue StandardError => e
      Rails.logger.error("[Firms::NotifyActivated] notification failed firm_id=#{firm.id} #{e.class}: #{e.message}")
    end
  end
end
