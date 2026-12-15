# == Schema Information
#
# Table name: users
#
#  id              :bigint           not null, primary key
#  deleted_at      :datetime
#  email           :string
#  name            :string           not null
#  password_digest :string           not null
#  phone           :string           not null
#  role            :integer          default("user"), not null
#  token_version   :integer          default(0), not null
#  verified        :boolean          default(FALSE), not null
#  created_at      :datetime         not null
#  updated_at      :datetime         not null
#
# Indexes
#
#  index_users_on_email          (email) UNIQUE WHERE (email IS NOT NULL)
#  index_users_on_email_trigram  (lower((email)::text) gin_trgm_ops) USING gin
#  index_users_on_name_trigram   (lower((name)::text) gin_trgm_ops) USING gin
#  index_users_on_phone          (phone) UNIQUE
#  index_users_on_phone_trigram  (lower((phone)::text) gin_trgm_ops) USING gin
#  index_users_on_role           (role)
#
class User < ApplicationRecord
  include ImageValidation

  # No public endpoint lists users, and no public association reaches one: nothing is public.
  ransack_tiers admin: %w[ id name phone email role verified created_at updated_at deleted_at ],
                admin_associations: %w[ firms articles subscriptions ]

  has_secure_password
  # The default scope hides deleted users, and a deleted account stays as a tombstone that payment
  # records still point at: every belongs_to reaching a User needs with_deleted: true.
  acts_as_paranoid

  # user        -> normal village resident
  # firm_admin  -> firm owner, can add/manage own firms while subscribed
  # super_admin -> developers / platform admins
  # admin       -> content reviewer: publishes without a subscription and reviews submissions
  enum :role, { user: 0, firm_admin: 1, super_admin: 2, admin: 3 }, default: :user, validate: true

  # The verified badge. Granted and removed by super admins only (the dashboard user form and
  # PATCH /api/v1/admin/users/:id); no signup or profile path permits it. Independent of role and
  # subscription, and public: PublicUserSerializer shows it to everyone.
  validates :verified, inclusion: { in: [ true, false ] }

  # Roles that review submissions and whose own firms show without a subscription.
  REVIEWER_ROLES = %w[ admin super_admin ].freeze
  # Pending firms (and, separately, pending articles) one author may have waiting for review.
  MAX_PENDING_SUBMISSIONS = 3

  scope :reviewers, -> { where(role: REVIEWER_ROLES) }

  has_many :firms, foreign_key: :owner_id, inverse_of: :owner, dependent: :restrict_with_error
  has_many :articles, foreign_key: :author_id, inverse_of: :author, dependent: :restrict_with_error
  has_many :subscriptions, dependent: :restrict_with_error
  has_many :listings, foreign_key: :owner_id, inverse_of: :owner, dependent: :restrict_with_error
  has_many :favorites, dependent: :delete_all
  has_many :article_reactions, dependent: :delete_all
  # Kept when the account is deleted, like its articles (the author shows as a tombstone).
  has_many :comments, dependent: nil
  # Moderation history: kept with the account's tombstone.
  has_many :listing_reports, foreign_key: :reporter_id, inverse_of: :reporter, dependent: nil
  has_many :notifications, dependent: :delete_all
  has_many :devices, dependent: :nullify
  has_many :topic_subscriptions, dependent: :delete_all
  # Reviewer two-factor sign-in. Kept on soft delete: a restored reviewer keeps their device.
  has_one  :totp_credential, dependent: nil
  has_many :recovery_codes, dependent: nil
  # The profile picture (PUT /api/v1/me/avatar). The app scales it down to 512px before upload.
  # Purged with the account (Users::DeleteAccount) and on any destroy, soft or not.
  has_one_attached :avatar
  AVATAR_MAX_SIZE = 2.megabytes

  normalizes :phone, with: ->(phone) { phone.to_s.gsub(/[^\d+]/, "") }
  normalizes :email, with: ->(email) { email.strip.downcase.presence }

  validates :name, presence: true, length: { maximum: 100 }
  validates :phone, presence: true, uniqueness: true, format: { with: /\A\+?\d{8,15}\z/ }

  EGYPTIAN_MOBILE = /\A01[0125]\d{8}\z/
  validates :phone, format: { with: EGYPTIAN_MOBILE, message: :egyptian_mobile },
                    on: :profile_update, if: :will_save_change_to_phone?
  validates :email, uniqueness: true, format: { with: URI::MailTo::EMAIL_REGEXP }, allow_nil: true
  # Also needs a dot in the domain (EMAIL_REGEXP accepts "a@b"). Anchored at both ends.
  validates :email, format: { with: /\A[^@\s]+@[^@\s]+\.[^@\s.]+\z/ }, allow_nil: true,
                    if: -> { will_save_change_to_email? && !errors.of_kind?(:email, :invalid) }
  validates :password, length: { minimum: 8, maximum: 72 }, allow_nil: true
  validate :avatar_is_valid, if: -> { attachment_changes.key?("avatar") && avatar.attached? }

  scope :not_deleted, -> { where(deleted_at: nil) }

  # Bearer tokens and dashboard sessions record token_version when issued; bumping it revokes them
  # all. A new password bumps it in the same UPDATE, on every path that can set one (API, dashboard,
  # console). Deleting bumps it too, so restoring the user does not revive old tokens. A role change
  # does not: roles are read from this row on every request.
  before_save :revoke_tokens, if: -> { persisted? && will_save_change_to_password_digest? }
  after_destroy { User.unscoped.where(id:).update_counters(token_version: 1) }

  # Words that do not stand alone as a first name: "أم أحمد", "أبو علي", "عبد الله".
  NAME_PREFIXES = %w[ أم ام أبو ابو عبد ].freeze

  # What the apps call the user by (the home greeting, the seller card): the first word of the
  # name, or the first two when it starts with أم / أبو / عبد.
  def first_name
    words = name.to_s.split
    words.size > 1 && NAME_PREFIXES.include?(words.first) ? words.first(2).join(" ") : words.first.to_s
  end

  def deleted?
    deleted_at.present?
  end

  # Whether the user has finished setting up an authenticator app.
  def totp_enabled?
    totp_credential&.confirmed? || false
  end

  # Whether a token or session issued at `version` is still valid. A missing version means it was
  # issued before versions existed, which only version 0 still accepts.
  def token_version_current?(version)
    (version.nil? ? 0 : version) == token_version
  end

  def can_manage_firms?
    firm_admin? || reviewer?
  end

  def reviewer?
    REVIEWER_ROLES.include?(role)
  end

  # Has a public profile (UserPolicy#show?): something of theirs is already public in the apps.
  def publicly_visible?
    return false if deleted?

    firms.visible.exists? || articles.published.exists?
  end

  # Whether a new firm or article of this user goes live without review: reviewers always, firm
  # admins while subscribed. Everyone else submits it for review. The firm quota is a separate
  # check (can_add_firm?).
  def can_publish_directly?
    reviewer? || (firm_admin? && current_subscription.present?)
  end

  def current_subscription
    subscriptions.current.includes(:subscription_plan).order(:ends_at).first
  end

  # Reviewers are unlimited; firm admins need a current subscription with free slots.
  def can_add_firm?
    return true if reviewer?

    subscription = current_subscription
    subscription.present? && firms.count < subscription.subscription_plan.max_firms
  end

  def self.ransackable_scopes(auth_object = nil)
    %w[ not_deleted ]
  end

  private

  def avatar_is_valid
    validate_image(:avatar, avatar.blob, max_size: AVATAR_MAX_SIZE, size_label: "2MB")
  end

  def revoke_tokens
    self.token_version += 1
  end
end
