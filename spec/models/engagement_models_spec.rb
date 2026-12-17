require "rails_helper"

# Comments and favorites are polymorphic: these pin down what happens to them with their parent.
RSpec.describe "Polymorphic comments and favorites" do
  describe Comment do
    let(:article) { create(:article) }

    it "refuses a type that does not take comments" do
      comment = build(:comment, commentable: create(:firm))
      expect(comment).not_to be_valid
      expect(comment.errors[:commentable_type]).to be_present
    end

    it "keeps the parent's comments_count to the live comments" do
      comments = create_list(:comment, 2, commentable: article)
      comments.first.destroy

      expect(article.reload.comments_count).to eq(1)
    end

    it "is soft-deleted with its parent and removed for good with a hard delete" do
      comment = create(:comment, commentable: article)

      article.destroy
      expect(Comment.with_deleted.find(comment.id)).to be_deleted

      Article.with_deleted.find(article.id).destroy_fully!
      expect(Comment.with_deleted.where(id: comment.id)).to be_empty
    end
  end

  describe Favorite do
    it "refuses a type that cannot be saved" do
      favorite = build(:favorite, favoritable: create(:category))
      expect(favorite).not_to be_valid
    end

    it "allows one per user and record" do
      favorite = create(:favorite, favoritable: create(:firm))
      expect { create(:favorite, user: favorite.user, favoritable: favorite.favoritable) }
        .to raise_error(ActiveRecord::RecordNotUnique)
    end

    it "tells which records of a page a user saved, one type at a time" do
      user = create(:user)
      saved, other = create_list(:firm, 2)
      create(:favorite, user:, favoritable: saved)
      create(:favorite, user:, favoritable: create(:article)) # another type with any id

      expect(Favorite.ids_for(user, [ saved, other ])).to eq(Set[saved.id])
      expect(Favorite.ids_for(nil, [ saved ])).to be_empty
    end

    it "leaves the favorites when a firm is deleted" do
      firm = create(:firm)
      create(:favorite, favoritable: firm)
      firm.destroy

      expect(Favorite.where(favoritable: firm)).to be_empty
    end
  end
end
