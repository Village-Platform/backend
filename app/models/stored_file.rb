# == Schema Information
#
# Table name: stored_files
#
#  id         :bigint           not null, primary key
#  data       :binary           not null
#  key        :string           not null
#  created_at :datetime         not null
#
# Indexes
#
#  index_stored_files_on_key  (key) UNIQUE
#

# Body of an Active Storage file kept in PostgreSQL (see ActiveStorage::Service::DatabaseService).
class StoredFile < ApplicationRecord
  validates :key, presence: true, uniqueness: true
end
