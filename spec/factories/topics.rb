# == Schema Information
#
# Table name: topics
#
#  id          :bigint           not null, primary key
#  description :text
#  key         :string           not null
#  name        :string           not null
#  public      :boolean          default(FALSE), not null
#  system      :boolean          default(FALSE), not null
#  created_at  :datetime         not null
#  updated_at  :datetime         not null
#
# Indexes
#
#  index_topics_on_key  (key) UNIQUE
#
FactoryBot.define do
  factory :topic do
    sequence(:key) { |n| "topic_#{n}" }
    sequence(:name) { |n| "موضوع #{n}" }
    public { false }

    trait(:listed) { public { true } }
  end
end
