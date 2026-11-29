# == Schema Information
#
# Table name: devices
#
#  id              :bigint           not null, primary key
#  app_version     :string
#  last_seen_at    :datetime
#  locale          :string
#  platform        :string           default("android"), not null
#  token           :string           not null
#  created_at      :datetime         not null
#  updated_at      :datetime         not null
#  installation_id :string           not null
#  user_id         :bigint
#
# Indexes
#
#  index_devices_on_installation_id  (installation_id) UNIQUE
#  index_devices_on_token            (token) UNIQUE
#  index_devices_on_user_id          (user_id)
#
# Foreign Keys
#
#  fk_rails_...  (user_id => users.id)
#
FactoryBot.define do
  factory :device do
    sequence(:installation_id) { |n| "install-#{n}" }
    sequence(:token) { |n| "fcm-token-#{n}" }
    platform { "android" }
  end
end
