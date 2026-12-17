module Admin
  # Manages which firms a user owns, from that user's own page.
  #
  # firms.owner_id is NOT NULL, so there is no "detach": every removal is a move to another
  # owner, and the caller has to say who. Creating a firm for a user is the ordinary firms
  # form with the owner prefilled; this controller only moves existing ones.
  #
  # Moves are all-or-nothing: several firms go in one transaction, so a refused owner or a
  # failed promotion leaves every firm where it was.
  class UserFirmsController < BaseController
    before_action :set_user

    # Attach one or more existing firms to this user (`firm_ids[]`; `firm_id` still works).
    def create
      firms = Firm.with_deleted.where(id: requested_ids(:firm_ids, :firm_id)).order(:name).to_a
      return refuse("اختر نشاطًا واحدًا على الأقل لضمه") if firms.empty?

      reassign(firms, @user)
    end

    # Move the checked firms (`ids[]`) to one new owner. Soft-deleted firms are left out: they
    # are restored first, as the page says.
    def transfer
      firms = @user.firms.where(id: requested_ids(:ids)).order(:name).to_a
      return refuse("حدد الأنشطة التي تريد نقلها أولاً") if firms.empty?

      reassign(firms, new_owner)
    end

    # One firm to a new owner (the old per-row form; kept for links and scripts that use it).
    def destroy
      reassign([ @user.firms.with_deleted.find(params[:id]) ], new_owner)
    end

    private

    def set_user
      @user = User.with_deleted.find(params[:user_id])
    end

    def new_owner
      User.find_by(id: params[:new_owner_id]) if params[:new_owner_id].present?
    end

    def requested_ids(*keys)
      keys.flat_map { |key| Array(params[key]) }.compact_blank.uniq
    end

    def reassign(firms, owner)
      return refuse("اختر المالك الجديد أولاً، فلا يمكن ترك نشاط بلا مالك") if owner.nil?

      Firm.transaction { firms.each { |firm| Firms::AssignOwner.call(firm:, owner:) } }
      redirect_back_or_to admin_user_path(@user, tab: "firms"), notice: moved_notice(firms, owner)
    rescue Firms::AssignOwner::InvalidOwner
      refuse("#{owner.name} لا يمكنه أن يكون مالكًا لهذه الأنشطة")
    end

    def moved_notice(firms, owner)
      return "تم نقل \"#{firms.first.name}\" إلى #{owner.name}" if firms.one?

      "تم نقل #{firms.size} أنشطة إلى #{owner.name}"
    end

    def refuse(message)
      redirect_back_or_to admin_user_path(@user, tab: "firms"), alert: message
    end
  end
end
