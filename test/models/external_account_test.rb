# frozen_string_literal: true

require "test_helper"

class ExternalAccountTest < ActiveSupport::TestCase
  test "secrets are encrypted in the database, username is not" do
    account = ExternalAccount.for(:livejournal)
    account.update_credentials(username: "stonechat", password: "hunter2")

    raw = ExternalAccount.connection.select_one("SELECT username, credentials FROM external_accounts WHERE id = #{account.id}")
    assert_equal "stonechat", raw["username"]
    assert_not_includes raw["credentials"], "hunter2"
    assert_not_includes raw["credentials"], "stonechat"
    account.reload
    assert_equal ["stonechat", "hunter2"], [account[:username], account[:password]]
  end

  test "username is read by the service's field name" do
    account = ExternalAccount.for(:flickr)
    account.update_credentials(user_id: "123@N04", access_token: "token")

    assert_equal "123@N04", account.reload.username
    assert_equal "123@N04", account[:user_id]
    assert_nil account[:username]
    assert_equal({ "access_token" => "token" }, account.credentials)
  end

  test "credentials encrypted with other keys read as empty" do
    account = save_undecryptable_credentials("birdnik")

    assert_predicate account, :undecryptable?
    assert_empty(account.credentials)
    assert_nil account[:password]
    assert_equal "prod-user", account[:username]
  end

  test "update_credentials replaces credentials encrypted with other keys" do
    account = save_undecryptable_credentials("birdnik")

    assert account.update_credentials(username: "birder", password: "pass")
    assert_not_predicate account, :undecryptable?
    account = ExternalAccount.find(account.id)
    assert_equal({ "password" => "pass" }, account.credentials)
    assert_equal "birder", account[:username]
  end

  test "update_credentials without secrets clears credentials encrypted with other keys" do
    account = save_undecryptable_credentials("birdnik")

    assert account.update_credentials(username: "birder", password: "")
    account = ExternalAccount.find(account.id)
    assert_not_predicate account, :undecryptable?
    assert_empty(account.credentials)
    assert_equal "birder", account[:username]
  end

  test "clear_secret replaces credentials encrypted with other keys" do
    account = save_undecryptable_credentials("birdnik")
    account.clear_secret(:password)

    account = ExternalAccount.find(account.id)
    assert_empty(account.credentials)
    assert_equal "prod-user", account[:username]
  end

  test "readable credentials are not undecryptable" do
    assert_not_predicate save_birdnik_credentials, :undecryptable?
  end

  test "rejects unknown service" do
    assert_not ExternalAccount.new(service: "myspace").valid?
  end

  test "for returns a new record with empty credentials for a service without them" do
    account = ExternalAccount.for(:flickr)
    assert_predicate account, :new_record?
    assert_equal "flickr", account.service
    assert_nil account[:access_token]
  end

  test "update_credentials keeps saved secrets when blank ones are given" do
    account = ExternalAccount.create!(service: "birdnik", username: "birder", credentials: { password: "pass" })

    assert account.update_credentials(username: "birder2", password: "")
    account.reload
    assert_equal ["birder2", "pass"], [account[:username], account[:password]]
  end

  test "update_credentials removes blanked plain fields" do
    account = ExternalAccount.create!(service: "birdnik", username: "birder", credentials: { password: "pass" })

    account.update_credentials(username: "")
    account.reload
    assert_nil account.username
    assert_equal({ "password" => "pass" }, account.credentials)
  end

  test "update_credentials ignores fields of other services" do
    account = ExternalAccount.for(:birdnik)
    account.update_credentials(username: "birder", user_id: "123@N04", access_token: "token")

    account.reload
    assert_equal "birder", account.username
    assert_empty account.credentials
  end

  test "clear_secret removes one secret" do
    account = ExternalAccount.create!(service: "flickr", username: "123@N04", credentials: { access_token: "token", access_secret: "secret" })
    account.clear_secret(:access_token)

    account.reload
    assert_equal({ "access_secret" => "secret" }, account.credentials)
    assert_equal "123@N04", account[:user_id]
  end

  test "clear_secret refuses fields that are not secrets of the service" do
    account = ExternalAccount.create!(service: "birdnik", username: "birder", credentials: { password: "pass" })

    assert_raises(ArgumentError) { account.clear_secret(:username) }
    assert_raises(ArgumentError) { account.clear_secret(:access_token) }
  end
end
