class ArticlePolicy < ApplicationPolicy
  def index?   = true
  def show?    = true
  # Any signed-in user; Articles::Create decides whether it is approved or waits for review.
  def create?  = user.present?
  def update?  = super_admin? || author?
  def destroy? = super_admin? || author?
  # Approve / reject a submission (Articles::Review): admins and super admins.
  def review? = reviewer?
  # Save to the user's favorites: any signed-in user, on any article they can open.
  def favorite? = user.present?
  # React and comment: signed-in users, on published articles only (not drafts under review).
  def react?   = super_admin? || (user.present? && record.published?)
  def comment? = super_admin? || (user.present? && record.published?)

  def permitted_attributes
    %i[title body kind published_at]
  end

  private

  def author?
    user.present? && record.author_id == user.id
  end

  class Scope < ApplicationPolicy::Scope
    # Public: published articles. Authors also see their own (pending, rejected, scheduled);
    # reviewers see every article.
    def resolve
      return scope.all if reviewer?
      return scope.published if user.nil?

      scope.published.or(scope.where(author_id: user.id))
    end
  end
end
