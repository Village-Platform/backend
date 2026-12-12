class ListingPolicy < ApplicationPolicy
  ATTRIBUTES = %i[ category_id title description price price_type condition location_note ].freeze

  def index?   = true
  def show?    = true
  def create?  = user.present?
  def update?  = super_admin? || owner?
  def destroy? = super_admin? || owner?
  def favorite? = user.present?
  def report?  = user.present? && !owner?
  def review?  = reviewer?

  def permitted_attributes = ATTRIBUTES

  private

  def owner?
    user.present? && record.owner_id == user.id
  end

  class Scope < ApplicationPolicy::Scope
    def resolve
      return scope.all if reviewer?
      return scope.visible if user.nil?

      scope.visible.or(scope.where(owner_id: user.id))
    end
  end
end
