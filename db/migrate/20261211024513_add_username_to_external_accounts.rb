# frozen_string_literal: true

# Moves the non-secret field of each service out of encrypted `credentials` into a plain `username` column.
class AddUsernameToExternalAccounts < ActiveRecord::Migration[8.1]
  class MigrationExternalAccount < ActiveRecord::Base
    self.table_name = "external_accounts"
    serialize :credentials, coder: JSON, type: Hash
    encrypts :credentials
  end

  USERNAME_FIELDS = { "flickr" => "user_id", "livejournal" => "username", "birdnik" => "username" }.freeze

  def up
    add_column :external_accounts, :username, :string

    MigrationExternalAccount.reset_column_information
    each_decryptable_account do |account, field|
      account.update!(username: account.credentials[field].presence, credentials: account.credentials.except(field))
    end
  end

  def down
    each_decryptable_account do |account, field|
      account.update!(credentials: account.credentials.merge(field => account.username).compact_blank)
    end

    remove_column :external_accounts, :username
  end

  private

  # Credentials encrypted with other keys (e.g. a production dump loaded locally) are left as is.
  def each_decryptable_account
    MigrationExternalAccount.find_each do |account|
      account.credentials
      yield account, USERNAME_FIELDS.fetch(account.service)
    rescue ActiveRecord::Encryption::Errors::Decryption
      next
    end
  end
end
