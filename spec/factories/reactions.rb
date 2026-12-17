FactoryBot.define do
  factory :reaction do
    user
    association :reactable, factory: :article
    kind { :like }
  end
end
