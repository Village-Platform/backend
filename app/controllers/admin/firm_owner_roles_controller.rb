module Admin
  # Makes users who own exactly one firm firm admins (Users::PromoteSingleFirmOwners), for operators
  # without a shell: the page lists who would change, the button writes it. Reviewers can read the
  # list; only super admins apply it (create is a write, Admin::BaseController).
  class FirmOwnerRolesController < BaseController
    def index
      @users = Users::PromoteSingleFirmOwners.candidates
    end

    def create
      count = Users::PromoteSingleFirmOwners.apply!.size
      notice = count.zero? ? "كل أصحاب النشاط الواحد مديرو أنشطة بالفعل." : "تمت ترقية #{count} مستخدم إلى مدير نشاط."
      redirect_to admin_firm_owner_roles_path, notice:
    end
  end
end
