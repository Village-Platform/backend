require "rails_helper"

# Reactions are polymorphic (Reactable): these pin down the rules and what happens with the parent.
RSpec.describe Reaction do
  let(:article) { create(:article) }

  it "refuses a type that does not take reactions yet" do
    reaction = build(:reaction, reactable: create(:firm))
    expect(reaction).not_to be_valid
    expect(reaction.errors[:reactable_type]).to be_present
  end

  it "allows one per user and record" do
    reaction = create(:reaction, reactable: article)
    expect { create(:reaction, user: reaction.user, reactable: article, kind: :love) }
      .to raise_error(ActiveRecord::RecordNotUnique)
  end

  it "counts a page of records of one type, with the user's own reaction" do
    user = create(:user)
    other = create(:article)
    create(:reaction, user:, reactable: article, kind: :love)
    create(:reaction, reactable: article, kind: :love)
    create(:reaction, reactable: article, kind: :pray)

    summary = Reactions::Summary.load([ article, other ], user)

    expect(summary.counts(article.id)).to eq("like" => 0, "love" => 2, "pray" => 1)
    expect(summary.counts(other.id)).to eq("like" => 0, "love" => 0, "pray" => 0)
    expect(summary.mine(article.id)).to eq("love")
    expect(Reactions::Summary.load([ article ], nil).mine(article.id)).to be_nil
  end

  it "outlives a soft delete of its record and goes with a hard delete" do
    reaction = create(:reaction, reactable: article)

    article.destroy
    expect(described_class.exists?(reaction.id)).to be(true)

    Article.with_deleted.find(article.id).destroy_fully!
    expect(described_class.exists?(reaction.id)).to be(false)
  end

  it "goes with the user's account" do
    reaction = create(:reaction, reactable: article)
    reaction.user.destroy_fully!

    expect(described_class.exists?(reaction.id)).to be(false)
  end
end
