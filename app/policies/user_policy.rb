class UserPolicy < ApplicationPolicy
  def index?  = super_admin?
  def update? = super_admin?

  # A public profile (GET /api/v1/users/:id) exists only for people who already show something in
  # the apps: a live firm or a published article. Anyone else answers 404, so walking the ids does
  # not list every account holder's name. Users always see their own.
  def show? = super_admin? || record == user || record.publicly_visible?
end
