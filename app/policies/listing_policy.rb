class ListingPolicy < ApplicationPolicy
  # The sub-type's fields come separately, as listing[attributes] (ListingAttributesParam).
  # is_inspected is set by reviewers only (Admin::ListingsController, the admin API).
  ATTRIBUTES = %i[ category_id title description price price_type condition location_note
                   deal_type rent_period advertiser_type price_unit location_area ].freeze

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
