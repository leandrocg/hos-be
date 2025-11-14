class OauthToken < ApplicationRecord
  validates :session_id, presence: true
  validates :provider, presence: true
end


