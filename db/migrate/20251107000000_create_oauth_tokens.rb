class CreateOauthTokens < ActiveRecord::Migration[7.1]
  def change
    create_table :oauth_tokens do |t|
      t.string :session_id, null: false
      t.string :provider, null: false, default: "google"
      t.text :access_token
      t.text :refresh_token
      t.datetime :expires_at

      t.timestamps
    end
    add_index :oauth_tokens, [:session_id, :provider], unique: true
  end
end


