# frozen_string_literal: true

# Moves third-party credentials out of `settings` into encrypted `external_accounts`.
class CreateExternalAccounts < ActiveRecord::Migration[8.1]
  class MigrationSetting < ActiveRecord::Base
    self.table_name = "settings"
    serialize :value, coder: YAML
  end

  class MigrationExternalAccount < ActiveRecord::Base
    self.table_name = "external_accounts"
    serialize :credentials, coder: JSON, type: Hash
    encrypts :credentials
  end

  # setting key => [service, { setting field => credentials field }]
  MAPPING = {
    "flickr_admin" => ["flickr", { "user_id" => "user_id", "access_token" => "access_token", "access_secret" => "access_secret" }],
    "lj_user" => ["livejournal", { "name" => "username", "password" => "password" }],
    "birdnik_user" => ["birdnik", { "name" => "username", "password" => "password" }],
  }.freeze

  def up
    create_table :external_accounts do |t|
      t.string :service, null: false, index: { unique: true }
      t.text :credentials
      t.timestamps
    end

    MAPPING.each do |key, (service, fields)|
      setting = MigrationSetting.find_by(key: key)
      next unless setting

      value = setting.value.to_h.stringify_keys
      credentials = fields.to_h { |from, to| [to, value[from]] }.compact_blank
      MigrationExternalAccount.create!(service: service, credentials: credentials)
      setting.destroy!
    end
  end

  def down
    MAPPING.each do |key, (service, fields)|
      account = MigrationExternalAccount.find_by(service: service)
      next unless account

      MigrationSetting.create!(key: key, value: fields.to_h { |from, to| [from, account.credentials[to].to_s] })
    end

    drop_table :external_accounts
  end
end
