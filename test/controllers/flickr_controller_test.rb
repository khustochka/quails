# frozen_string_literal: true

require "test_helper"

class FlickrControllerTest < ActionController::TestCase
  class FakeFlickr
    def get_request_token(*)
      { "oauth_token" => "req-token", "oauth_token_secret" => "req-secret" }
    end

    def get_authorize_url(token, *)
      "https://www.flickr.com/services/oauth/authorize?oauth_token=#{token}"
    end

    def get_access_token(*)
      { "user_nsid" => "123@N04", "oauth_token" => "acc-token", "oauth_token_secret" => "acc-secret" }
    end
  end

  def with_fake_flickr
    original = Flickr::Client.method(:new)
    Flickr::Client.define_singleton_method(:new) { Flickr.result(FakeFlickr.new) }
    yield
  ensure
    Flickr::Client.define_singleton_method(:new, original)
  end

  test "auth starts authorization even when a token is saved" do
    ExternalAccount.create!(service: "flickr", credentials: { access_token: "old", access_secret: "old" })
    login_as_admin
    with_fake_flickr { get :auth }

    assert_redirected_to "https://www.flickr.com/services/oauth/authorize?oauth_token=req-token"
  end

  test "auth callback saves the access token" do
    login_as_admin
    with_fake_flickr do
      get :auth
      get :auth, params: { oauth_token: "req-token", oauth_verifier: "verifier" }
    end

    assert_redirected_to external_accounts_path
    account = ExternalAccount.for(:flickr)
    assert_equal "123@N04", account[:user_id]
    assert_equal({ "access_token" => "acc-token", "access_secret" => "acc-secret" }, account.credentials)
  end
end
