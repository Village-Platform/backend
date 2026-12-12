module Admin
  # Hands the firms imported under a staff account to the users registered with their phone numbers
  # (Firms::BackfillOwners, #244), for operators without a shell. Pick the account, read the
  # preview, apply. Reviewers can read the preview; only super admins apply it (create is a write).
  class FirmOwnerBackfillsController < BaseController
    def index
      @accounts = system_accounts.order(:id)
      @firm_counts = Firm.where(owner_id: @accounts.select(:id)).group(:owner_id).count
      @system_owner = @accounts.find_by(id: params[:owner_id]) if params[:owner_id].present?
      @plan = Firms::BackfillOwners.plan(system_owner: @system_owner) if @system_owner
    end

    def create
      owner = system_accounts.find(params.require(:owner_id))
      result = Firms::BackfillOwners.apply!(system_owner: owner)

      flash[:notice] = result.assigned.empty? ? "مفيش أنشطة اتنقلت." : "تم نقل #{result.assigned.size} نشاط لأصحابها."
      if result.failed.any?
        flash[:alert] = "فشل نقل #{result.failed.size} نشاط: " +
                        result.failed.map { |firm, message| "#{firm.name} (#{message})" }.join("، ")
      end
      redirect_to admin_firm_owner_backfills_path(owner_id: owner.id)
    end

    private

    # Staff accounts that own firms: the only accounts whose firms the backfill may move.
    def system_accounts = User.reviewers.not_deleted.where(id: Firm.select(:owner_id))
  end
end
