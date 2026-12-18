class WantedRequestPolicy < ApplicationPolicy
  def index?   = true
  def show?    = true
  def create?  = user.present?
  def close?   = super_admin? || owner?
  # "عندي اللي بيدوّر عليه": signed-in users other than the requester, on a request people can see.
  def contact? = super_admin? || (user.present? && !owner? && record.active?)
  def review?  = reviewer?

  private

  def owner? = user.present? && record.owner_id == user.id

  class Scope < ApplicationPolicy::Scope
    def resolve
      return scope.all if reviewer?
      return scope.visible if user.nil?

      scope.visible.or(scope.where(owner_id: user.id))
    end
  end
end
