class CommentPolicy < ApplicationPolicy
  # Writing one is the parent's policy `comment?` (e.g. ArticlePolicy: signed-in, published).
  def update?  = super_admin? || author?
  # Its author, or a reviewer moderating the thread.
  def destroy? = reviewer? || author?

  private

  def author?
    user.present? && record.user_id == user.id
  end
end
