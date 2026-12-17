# A model users can save to their favorites (Favorite). Include it, add the class name to
# Favorite::FAVORITABLE_TYPES, a `favorite?` to its policy and `concerns: :favoritable` to its route.
module Favoritable
  extend ActiveSupport::Concern

  included do
    # A soft delete runs this too (acts_as_paranoid runs the destroy callbacks): the record leaves
    # everyone's favorites, as a hidden one could not be opened from there anyway.
    has_many :favorites, as: :favoritable, inverse_of: :favoritable, dependent: :delete_all
  end
end
