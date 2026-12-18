module Users
  # Deletes a user's account at their request (Google Play account-deletion policy).
  #
  # The users row is kept as an anonymised tombstone: other rows (articles, reviews) still point at
  # it. Everything personal is removed: firms, marketplace listings, wanted requests, saved searches and favorites, notifications, the profile picture,
  # and the user's own name / phone / email / password. Their phones become guests and leave the user's push topics.
  # Authentication refuses any user with `deleted_at` set.
  class DeleteAccount
    DELETED_NAME = "حساب محذوف".freeze

    def self.call(user:) = new(user:).call

    def initialize(user:)
      @user = user
    end

    def call
      raise ArgumentError, "Super admins cannot delete their own account" if @user.super_admin?

      @user.with_lock do
        # Firm is soft-deletable: destroy would only hide the rows, and the default scope would skip
        # firms the owner had already deleted. Both kinds hold the user's contact details.
        @user.firms.with_deleted.find_each(&:destroy_fully!)
        # Listings too: their details show the seller's phone. Their photos go with them.
        @user.listings.with_deleted.find_each(&:destroy_fully!)
        # Wanted requests hold the user's own words and hand out their phone.
        WantedRequest.where(owner: @user).delete_all
        SavedSearch.where(user: @user).delete_all
        @user.favorites.delete_all
        @user.notifications.delete_all
        @user.devices.each { |device| Devices::Detach.call(device:) }
        @user.topic_subscriptions.delete_all
        @user.avatar.purge if @user.avatar.attached?
        TotpCredential.where(user: @user).delete_all
        RecoveryCode.where(user: @user).delete_all

        @user.update_columns(
          name: DELETED_NAME,
          phone: tombstone_phone,
          email: nil,
          password_digest: BCrypt::Password.create(SecureRandom.base58(32)),
          # update_columns skips the model's revocation callbacks, so revoke here: a restored
          # tombstone must not revive the old tokens.
          token_version: @user.token_version + 1,
          role: User.roles[:user],
          deleted_at: Time.current,
          updated_at: Time.current
        )
      end

      @user
    end

    private

    # Unique per user, unchanged by phone normalization, and longer than the 15 digits a real
    # phone may have, so it can never collide with a number someone registers later.
    def tombstone_phone
      "+#{'0' * 16}#{@user.id}"
    end
  end
end
