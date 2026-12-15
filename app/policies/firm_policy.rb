class FirmPolicy < ApplicationPolicy
  BASE_ATTRIBUTES = [
    :category_id, :name, :description, :phone, :whatsapp, :facebook_url, :address, :latitude, :longitude, :working_hours,
    # Structured hours (Firms::HoursInput).
    :is_24h, :hours_note, { hours: %i[ day_of_week opens_at closes_at is_closed ] },
    { same_hours: [ :opens_at, :closes_at, { closed_days: [] } ] }
  ].freeze

  def index?   = true
  def show?    = true
  # Any signed-in user; Firms::Create decides whether it goes live or waits for review.
  def create?  = user.present?
  def update?  = super_admin? || owner?
  def destroy? = super_admin? || owner?
  # Approve / suspend by setting `status` through update; sent to the apps in FirmSerializer's `can`.
  def moderate? = super_admin?
  # Approve / reject a submission (Firms::Review): admins and super admins.
  def review? = reviewer?
  # Save to the user's favorites (FavoritesController): any signed-in user.
  def favorite? = user.present?

  # Only super admins can change the status (approve / suspend).
  def permitted_attributes
    moderate? ? BASE_ATTRIBUTES + %i[ status is_featured ] : BASE_ATTRIBUTES
  end

  private

  def owner?
    user.present? && record.owner_id == user.id
  end

  class Scope < ApplicationPolicy::Scope
    # Public: visible firms. Owners also see all of their own firms; reviewers see every firm, to
    # open the submissions they review.
    def resolve
      return scope.all if reviewer?
      return scope.visible if user.nil?

      scope.visible.or(scope.where(owner_id: user.id))
    end
  end
end
