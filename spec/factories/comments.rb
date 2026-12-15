FactoryBot.define do
  factory :comment do
    association :commentable, factory: :article
    user
    body { "تعليق" }
  end
end
