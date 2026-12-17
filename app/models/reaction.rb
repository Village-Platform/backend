# A user's reaction (like / love / pray) to a Reactable record: articles now, firms and listings
# later (REACTABLE_TYPES). One per user and record (unique index); reacting again with another kind
# changes it in place.
# == Schema Information
#
# Table name: reactions
#
#  id             :bigint           not null, primary key
#  kind           :integer          not null
#  reactable_type :string           not null
#  created_at     :datetime         not null
#  updated_at     :datetime         not null
#  reactable_id   :bigint           not null
#  user_id        :bigint           not null
#
# Indexes
#
#  index_reactions_on_reactable_and_kind  (reactable_type,reactable_id,kind)
#  index_reactions_uniqueness             (user_id,reactable_type,reactable_id) UNIQUE
#
# Foreign Keys
#
#  fk_rails_...  (user_id => users.id) ON DELETE => cascade
#
class Reaction < ApplicationRecord
  # The models people can react to; a type outside this list is refused.
  REACTABLE_TYPES = %w[ Article ].freeze

  # Keys are a contract with the apps (Android's Reaction enum): add new ones, never rename.
  enum :kind, { like: 0, love: 1, pray: 2 }, validate: true

  belongs_to :user, inverse_of: :reactions
  belongs_to :reactable, polymorphic: true

  validates :reactable_type, inclusion: { in: REACTABLE_TYPES }
end
