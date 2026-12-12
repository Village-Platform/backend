# == Schema Information
#
# Table name: home_banners
#
#  id          :bigint           not null, primary key
#  active      :boolean          default(TRUE), not null
#  description :text
#  destination :string
#  position    :integer          default(0), not null
#  title       :string           not null
#  created_at  :datetime         not null
#  updated_at  :datetime         not null
#
# Indexes
#
#  index_home_banners_on_active_and_position  (active,position)
#
FactoryBot.define do
  factory :home_banner do
    sequence(:title) { |n| "Home banner #{n}" }
    position { 0 }
    active { true }

    after(:build) do |banner|
      banner.image.attach(io: Rails.root.join("spec/fixtures/files/receipt.png").open,
                          filename: "receipt.png", content_type: "image/png") unless banner.image.attached?
    end
  end
end
