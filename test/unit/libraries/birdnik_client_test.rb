# frozen_string_literal: true

require "test_helper"

class BirdnikClientTest < ActiveSupport::TestCase
  CALLBACK = "http://quails.test/api/external_checklists"
  CREDENTIALS = { username: "birder", password: "pass" }.freeze

  setup do
    save_birdnik_credentials
  end

  def client
    Birdnik::Client.new(base_url: "http://birdnik.test/", token: "secret")
  end

  test "requests preload with credentials, callback url and bearer token" do
    stub = stub_request(:post, "http://birdnik.test/preloads")
      .with(body: { credentials: CREDENTIALS, callback_url: CALLBACK }.to_json, headers: { "Authorization" => "Bearer secret", "Content-Type" => "application/json" })
      .to_return(status: 202)

    client.request_preload(callback_url: CALLBACK)

    assert_requested stub
  end

  test "requests fetch of checklists" do
    stub = stub_request(:post, "http://birdnik.test/fetches")
      .with(body: { credentials: CREDENTIALS, external_ids: %w(S1 S2), callback_url: CALLBACK }.to_json, headers: { "Authorization" => "Bearer secret" })
      .to_return(status: 202)

    client.request_fetch(external_ids: %w(S1 S2), callback_url: CALLBACK)

    assert_requested stub
  end

  test "raises on error response" do
    stub_request(:post, "http://birdnik.test/preloads").to_return(status: 500)

    error = assert_raises(Birdnik::Client::Error) { client.request_preload(callback_url: CALLBACK) }
    assert_equal "Birdnik responded with 500.", error.message
  end

  test "raises when Birdnik is unreachable" do
    stub_request(:post, "http://birdnik.test/preloads").to_raise(Errno::ECONNREFUSED)

    assert_raises(Birdnik::Client::Error) { client.request_preload(callback_url: CALLBACK) }
  end

  test "raises when url is not configured" do
    assert_raises(Birdnik::Client::Error) { Birdnik::Client.new(base_url: nil) }
  end

  test "raises when credentials are not set" do
    Settings.find_by!(key: "birdnik_user").update!(value: { "name" => "birder", "password" => "" })

    error = assert_raises(Birdnik::Client::Error) { client }
    assert_equal "Birdnik credentials are not set.", error.message
  end
end
