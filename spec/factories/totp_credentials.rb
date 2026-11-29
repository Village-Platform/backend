# == Schema Information
#
# Table name: totp_credentials
#
#  id                 :bigint           not null, primary key
#  confirmed_at       :datetime
#  failed_attempts    :integer          default(0), not null
#  last_used_timestep :bigint
#  locked_at          :datetime
#  otp_secret         :text             not null
#  created_at         :datetime         not null
#  updated_at         :datetime         not null
#  user_id            :bigint           not null
#
# Indexes
#
#  index_totp_credentials_on_user_id  (user_id) UNIQUE
#
# Foreign Keys
#
#  fk_rails_...  (user_id => users.id) ON DELETE => cascade
#
FactoryBot.define do
  factory :totp_credential do
    user
    otp_secret { ROTP::Base32.random }

    trait(:confirmed) { confirmed_at { Time.current } }
  end
end
