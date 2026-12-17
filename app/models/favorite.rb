# Something a user saved: a market listing, a firm or an article (Favorite::FAVORITABLE_TYPES).
# One per user and record, enforced by a unique index.
class Favorite < ApplicationRecord
  # The models that can be saved; a type outside this list is refused. Also the order of the
  # apps' Favorites tabs.
  FAVORITABLE_TYPES = %w[ Listing Firm Article ].freeze

  belongs_to :user, inverse_of: :favorites
  belongs_to :favoritable, polymorphic: true

  validates :favoritable_type, inclusion: { in: FAVORITABLE_TYPES }

  # The ids, among `records` (all of one class), that `user` saved: one query per page, handed to
  # the serializers. Empty for guests.
  def self.ids_for(user, records)
    records = Array(records)
    return Set.new if user.nil? || records.empty?

    where(user:, favoritable_type: records.first.class.polymorphic_name, favoritable_id: records.map(&:id))
      .pluck(:favoritable_id).to_set
  end
end
