FactoryBot.define do
  factory :favorite do
    user
    association :favoritable, factory: %i[listing active]
  end
end
