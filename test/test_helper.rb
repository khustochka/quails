# frozen_string_literal: true

# Required to prevent vips issues on MacOS
# See https://github.com/libvips/ruby-vips/issues/155
require "vips"

# Rails is not loaded yet here, so ActiveSupport's `in?` or `present?` is not available.
if %w(true 1).include?(ENV["COVERAGE"])
  require "simplecov"
  # Allows running a suite into its own coverage dir (e.g. to compare system vs
  # non-system coverage) instead of merging into the default one.
  SimpleCov.coverage_dir(ENV["COVERAGE_DIR"]) if ENV["COVERAGE_DIR"]
  SimpleCov.start "rails" do
    # Excluded from the report so the percentage reflects code we intend to test:
    # obsolete analytics, and code that cannot be exercised without a third-party service.
    skip "app/helpers/shynet_helper.rb"
    skip "app/helpers/google_analytics_helper.rb"
    skip "app/models/ioc_taxon.rb"
    skip "app/models/flickr_upload.rb"
    skip "app/controllers/content_security_controller.rb"
    skip "app/controllers/flickr_controller.rb"
    skip "app/channels/"

    # Jobs that only do Flickr round trips.
    skip "app/jobs/flickr_to_storage_job.rb"
    skip "app/jobs/flickr_upload_job.rb"
    skip "lib/flickr/client.rb"

    # These are tested, but cannot be measured: they load during boot, before the
    # parallel workers fork, so a worker never re-executes them. See PAPERCUTS.md.
    skip "lib/quails.rb"
    skip "lib/quails/env.rb"
    skip "lib/quails/revision.rb"
    skip "lib/core_ext"

    skip "lib/quails/middleware/reject_old_image_variations.rb"

    if ENV["TEAMCITY_VERSION"]
      at_exit do
        SimpleCov::Formatter::TeamcitySummaryFormatter.new.format(SimpleCov.result)
        # SimpleCov.result.format! # uncomment for additional detailed HTML report for TeamCity artifacts
      end
    end
  end
  # When running with COVERAGE=true consider also setting CI=true to eager load the code.
  # if spring is used app needs to be preloaded - also may need to be moved after File.expand_path('../../config/environment', __FILE__)
  # see https://github.com/colszowka/simplecov/issues/381#issuecomment-435356201
  # Rails.application.eager_load!
end

ENV["RAILS_ENV"] ||= "test"
ENV["SE_AVOID_STATS"] = "true" # Disable Chromedriver telemetry (probably not working)
# https://github.com/SeleniumHQ/selenium/pull/13173

require File.expand_path("../../config/environment", __FILE__)
require "rails/test_help"
require "webmock/minitest"

unless ENV["RM_INFO"]
  require "minitest/reporters"
  Minitest::Reporters.use!
end

Capybara.server = :puma, { Silent: true }

module ActiveSupport
  class TestCase
    parallelize(workers: :number_of_processors, threshold: 30)

    # Setup all fixtures in test/fixtures/*.yml for all tests in alphabetical order.
    fixtures :all

    include FactoryBot::Syntax::Methods

    delegate :url_for, to: :@controller

    def login_as_admin
      @request.session[:admin] = true
    end

    def with_direct_variant_urls
      ENV["QUAILS_DIRECT_VARIANT_URLS"] = "true"
      # Required by the Disk service to generate direct urls outside a request
      ActiveStorage::Current.url_options ||= { host: "www.example.com" }
      yield
    ensure
      ENV.delete("QUAILS_DIRECT_VARIANT_URLS")
    end

    def save_birdnik_credentials
      ExternalAccount.create!(service: "birdnik", username: "birder", credentials: { password: "pass" })
    end

    # Stores credentials encrypted with keys other than this environment's, as in a production dump.
    def save_undecryptable_credentials(service)
      account = ExternalAccount.create!(service: service, username: "prod-user")
      other_keys = ActiveRecord::Encryption::DerivedSecretKeyProvider.new("other-primary-key")
      raw = ActiveRecord::Encryption.with_encryption_context(key_provider: other_keys) do
        ActiveRecord::Encryption::Encryptor.new.encrypt({ password: "prod-pass" }.to_json)
      end
      ExternalAccount.connection.exec_update("UPDATE external_accounts SET credentials = $1 WHERE id = $2", "SQL", [raw, account.id])
      ExternalAccount.find(account.id)
    end

    # current path that preserves arguments after ? and # (unlike current_path)
    def current_path_info
      current_url.sub(%r{.*?://}, "")[%r{[/\?\#].*}] || "/"
    end

    # Reset locale to default. (There was a rarely happening failure caused by incorrect path was accessed because of
    # English locale leaking - probably due to multi-threading?)
    setup do
      I18n.locale = I18n.default_locale # rubocop:disable Rails/I18nLocaleAssignment
    end
  end
end
