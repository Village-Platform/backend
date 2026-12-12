module Admin
  # Rewrites firm phones saved before they were normalized (Firms::NormalizePhones), for operators
  # without a shell: the page lists what would change, the button writes it. Reviewers can read the
  # list; only super admins apply it (create is a write, Admin::BaseController).
  # The page also lists live firms sharing a number (Firms::DuplicatePhones), to fix by hand before
  # the unique index on firms.phone can be added.
  class FirmPhonesController < BaseController
    def index
      @changes = Firms::NormalizePhones.changes
      @duplicates = Firms::DuplicatePhones.groups
    end

    def create
      count = Firms::NormalizePhones.apply!.size
      notice = count.zero? ? "كل أرقام الأنشطة موحّدة بالفعل." : "تم توحيد #{count} رقم هاتف."
      redirect_to admin_firm_phones_path, notice:
    end
  end
end
