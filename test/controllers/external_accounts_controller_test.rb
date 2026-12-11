# frozen_string_literal: true

require "test_helper"

class ExternalAccountsControllerTest < ActionController::TestCase
  test "user cannot see external accounts" do
    assert_raise(ActionController::RoutingError) { get :index }
  end

  test "admin sees accounts without secrets" do
    ExternalAccount.create!(service: "birdnik", username: "birder", credentials: { password: "secret-pass" })

    login_as_admin
    get :index

    assert_response :success
    assert_select ".admin-shortcuts a[href='/settings']"
    assert_select "form[action='/settings/accounts/flickr'] input[name='external_account[access_token]'][type=password][data-1p-ignore]"
    assert_select "form[action='/settings/accounts/birdnik'] input[name='external_account[username]'][value='birder'][data-1p-ignore]"
    assert_select "form[action='/settings/accounts/birdnik'] input[name='external_account[password]'][placeholder='Saved']"
    assert_not_includes response.body, "secret-pass"
  end

  test "admin sees accounts encrypted with other keys" do
    save_undecryptable_credentials("birdnik")

    login_as_admin
    get :index

    assert_response :success
    assert_select "form[action='/settings/accounts/birdnik'] input[name='external_account[password]'][placeholder='Not set']"
    assert_select "p.undecryptable", text: /cannot be decrypted/, count: 1
    assert_select "form[action='/settings/accounts/birdnik'] input[name='external_account[username]'][value='prod-user']"
  end

  test "admin saves credentials" do
    login_as_admin
    patch :update, params: { service: "livejournal", external_account: { username: "stonechat", password: "pass" } }

    assert_redirected_to external_accounts_path
    account = ExternalAccount.find_by!(service: "livejournal")
    assert_equal ["stonechat", "pass"], [account[:username], account[:password]]
  end

  test "admin replaces credentials encrypted with other keys" do
    save_undecryptable_credentials("birdnik")

    login_as_admin
    patch :update, params: { service: "birdnik", external_account: { username: "birder", password: "pass" } }

    assert_redirected_to external_accounts_path
    account = ExternalAccount.find_by!(service: "birdnik")
    assert_equal ["birder", "pass"], [account[:username], account[:password]]
  end

  test "saving without secrets clears credentials encrypted with other keys" do
    save_undecryptable_credentials("birdnik")

    login_as_admin
    patch :update, params: { service: "birdnik", external_account: { username: "prod-user", password: "" } }

    account = ExternalAccount.find_by!(service: "birdnik")
    assert_not_predicate account, :undecryptable?
    assert_equal ["prod-user", nil], [account[:username], account[:password]]
  end

  test "blank secret keeps the saved one" do
    ExternalAccount.create!(service: "birdnik", username: "birder", credentials: { password: "pass" })

    login_as_admin
    patch :update, params: { service: "birdnik", external_account: { username: "birder2", password: "" } }

    account = ExternalAccount.find_by!(service: "birdnik")
    assert_equal ["birder2", "pass"], [account[:username], account[:password]]
  end

  test "clear link is shown only for saved secrets" do
    ExternalAccount.create!(service: "birdnik", username: "birder", credentials: { password: "pass" })

    login_as_admin
    get :index

    assert_select "a.clear-secret[href='/settings/accounts/birdnik/secrets/password'][data-method=delete]"
    assert_select "a.clear-secret[href^='/settings/accounts/flickr']", false
    assert_select "a.clear-secret[href^='/settings/accounts/livejournal']", false
  end

  test "admin clears a secret, keeping the rest of the account" do
    ExternalAccount.create!(service: "birdnik", username: "birder", credentials: { password: "pass" })

    login_as_admin
    delete :clear_secret, params: { service: "birdnik", field: "password" }

    assert_redirected_to external_accounts_path
    account = ExternalAccount.find_by!(service: "birdnik")
    assert_equal ["birder", nil], [account[:username], account[:password]]
  end

  test "clearing a non-secret field is not found" do
    ExternalAccount.create!(service: "birdnik", username: "birder", credentials: { password: "pass" })

    login_as_admin
    assert_raise(ActionController::RoutingError) do
      delete :clear_secret, params: { service: "birdnik", field: "username" }
    end
    assert_equal "birder", ExternalAccount.find_by!(service: "birdnik")[:username]
  end

  test "unknown service is not found" do
    login_as_admin
    assert_raise(ActionController::RoutingError) do
      patch :update, params: { service: "myspace", external_account: { username: "x" } }
    end
  end
end
