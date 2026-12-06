# frozen_string_literal: true

require "test_helper"

class SettingsControllerTest < ActionController::TestCase
  test "admin can see settings" do
    login_as_admin
    get :index
    assert_template "index"
    assert_select ".admin-shortcuts a[href='/settings/logbook']"
  end

  test "create new setting as a string" do
    login_as_admin
    post :save, params: { s: { new_setting: "this value" } }
    assert_equal "this value", Settings.find_by(key: :new_setting).value
  end

  test "create new setting as a Hash" do
    login_as_admin
    post :save, params: { s: { new_setting: { key: 1234, secret: 9876 } } }
    assert_equal({ "key" => "1234", "secret" => "9876" }, Settings.find_by(key: :new_setting).value)
  end

  test "update existing setting" do
    login_as_admin
    Settings.create(key: "old_setting", value: "old value")
    post :save, params: { s: { old_setting: "new value" } }
    assert_equal "new value", Settings.find_by(key: :old_setting).value
  end

  test "settings page shows saved Birdnik credentials" do
    login_as_admin
    Settings.create(key: "birdnik_user", value: { "name" => "birder", "password" => "secret" })
    get :index
    assert_select "input[name='s[birdnik_user][name]'][value='birder']"
    assert_select "input[name='s[birdnik_user][password]'][type=password]"
  end
end
