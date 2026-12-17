# A model people can react to (Reaction). Include it, add the class name to
# Reaction::REACTABLE_TYPES, a `react?` to its policy and `concerns: :reactable` to its route.
module Reactable
  extend ActiveSupport::Concern

  included do
    has_many :reactions, as: :reactable, inverse_of: :reactable, dependent: nil

    # Reactions outlive a soft delete (the record can be restored with them) and go with a hard
    # one (destroy_fully!), as the foreign key's cascade did for article_reactions.
    after_destroy :delete_reactions, if: -> { !respond_to?(:destroyed_fully?) || destroyed_fully? }
  end

  private

  # By query: a fully destroyed record is frozen, so its association cannot be touched.
  def delete_reactions
    Reaction.where(reactable_type: self.class.polymorphic_name, reactable_id: id).delete_all
  end
end
