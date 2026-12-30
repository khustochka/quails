# frozen_string_literal: true

require "test_helper"

class ImportsControllerTest < ActionController::TestCase
  test "user does not see the review page" do
    assert_raise(ActionController::RoutingError) { get :index }
  end

  test "admin sees unimported checklists, newest first" do
    old = create(:external_checklist)
    failed = create(:external_checklist, status: "failed", error: "Boom")
    create(:external_checklist, status: "imported")

    login_as_admin
    get :index

    assert_response :success
    assert_equal [failed, old], assigns(:checklists).to_a
    assert_select "select.locus_select", 2
    assert_select "td", text: /Boom/
    assert_select "a[href=?]", ebird_submissions_path
  end

  test "checklist links to provided URL or to eBird" do
    with_url = create(:external_checklist, url: "https://birdnik.example/checklists/S1")
    without_url = create(:external_checklist)

    login_as_admin
    get :index

    assert_select "a[href=?]", "https://birdnik.example/checklists/S1", with_url.external_id
    assert_select "a[href=?]", "https://ebird.org/checklist/#{without_url.external_id}", without_url.external_id
  end

  test "admin menu shows the number of pending imports" do
    create_list(:external_checklist, 2)
    create(:external_checklist, status: "failed")

    login_as_admin
    get :index

    assert_select ".admin_menu a[href=?]", imports_path, "Imports (2)"
  end

  test "admin menu shows no count when there are no pending imports" do
    create(:external_checklist, status: "imported")

    login_as_admin
    get :index

    assert_select ".admin_menu a[href=?]", imports_path, "Imports"
  end

  test "admin sees a message when there is nothing to review" do
    login_as_admin
    get :index

    assert_response :success
    assert_select "form[action=?]", import_imports_path, false
    assert_select "p", "No checklists to review."
  end

  test "locus select preselects saved locus over suggested one" do
    create(:locus, name_en: "Cordite Trail")
    saved = Locus.find_by!(slug: "brovary")
    create(:external_checklist, location: "Cordite Trail", locus: saved)

    login_as_admin
    get :index

    assert_select "select.locus_select option[selected][value=?]", saved.id.to_s
  end

  test "locus select preselects suggested locus" do
    suggested = create(:locus, name_en: "Cordite Trail")
    create(:external_checklist, location: "Cordite Trail")

    login_as_admin
    get :index

    assert_select "select.locus_select option[selected][value=?]", suggested.id.to_s
  end

  test "import saves selected loci and requests checklists with locus" do
    locus = Locus.find_by!(slug: "brovary")
    to_set = create(:external_checklist)
    to_clear = create(:external_checklist, locus: locus)
    imported = create(:external_checklist, status: "imported")

    stub = stub_request(:post, "http://birdnik.test/fetches")
      .with(body: hash_including(external_ids: [to_set.external_id], callback_url: import_api_external_checklists_url))
      .to_return(status: 202)

    login_as_admin
    with_birdnik_url do
      post :import, params: { c: {
        to_set.id => { locus_id: locus.id },
        to_clear.id => { locus_id: "" },
        imported.id => { locus_id: locus.id },
      } }
    end

    assert_redirected_to imports_path
    assert_equal "Import of 1 checklists requested.", flash[:notice]
    assert_requested stub
    assert_equal locus, to_set.reload.locus
    assert_predicate to_set, :requested?
    assert_nil to_clear.reload.locus
    assert_predicate to_clear, :pending?
    assert_nil imported.reload.locus
  end

  test "import does not change locus of requested and failed checklists" do
    locus = Locus.find_by!(slug: "brovary")
    other = create(:locus)
    requested = create(:external_checklist, locus: locus, status: "requested")
    failed = create(:external_checklist, locus: locus, status: "failed")
    stub_request(:post, "http://birdnik.test/fetches").to_return(status: 202)

    login_as_admin
    with_birdnik_url do
      post :import, params: { c: { requested.id => { locus_id: other.id }, failed.id => { locus_id: "" } } }
    end

    assert_equal locus, requested.reload.locus
    assert_equal locus, failed.reload.locus
  end

  test "import saves locus of failed checklist without one" do
    locus = Locus.find_by!(slug: "brovary")
    failed = create(:external_checklist, status: "failed")
    stub_request(:post, "http://birdnik.test/fetches").to_return(status: 202)

    login_as_admin
    with_birdnik_url { post :import, params: { c: { failed.id => { locus_id: locus.id } } } }

    assert_equal locus, failed.reload.locus
    assert_predicate failed, :requested?
  end

  test "locus of requested checklist is shown as text" do
    locus = Locus.find_by!(slug: "brovary")
    create(:external_checklist, locus: locus, status: "requested")

    login_as_admin
    get :index

    assert_select "select.locus_select", false
    assert_select "td[data-external-checklist-locus]", locus.to_label
  end

  test "import without any locus does not call Birdnik" do
    checklist = create(:external_checklist)

    login_as_admin
    post :import, params: { c: { checklist.id => { locus_id: "" } } }

    assert_redirected_to imports_path
    assert_equal "No checklists with a locus to import.", flash[:notice]
    assert_predicate checklist.reload, :pending?
  end

  test "import reports Birdnik failure" do
    checklist = create(:external_checklist, locus: Locus.find_by!(slug: "brovary"))
    stub_request(:post, "http://birdnik.test/fetches").to_return(status: 503)

    login_as_admin
    with_birdnik_url { post :import }

    assert_redirected_to imports_path
    assert_equal "Import request failed: Birdnik responded with 503.", flash[:alert]
    assert_predicate checklist.reload, :failed?
  end

  test "user cannot import" do
    checklist = create(:external_checklist)

    assert_raise(ActionController::RoutingError) do
      post :import, params: { c: { checklist.id => { locus_id: Locus.find_by!(slug: "brovary").id } } }
    end
    assert_nil checklist.reload.locus
  end

  def with_birdnik_url(url = "http://birdnik.test")
    original = ENV["BIRDNIK_API_URL"]
    ENV["BIRDNIK_API_URL"] = url
    save_birdnik_credentials
    yield
  ensure
    ENV["BIRDNIK_API_URL"] = original
  end

  test "admin requests preload with API callback url" do
    stub = stub_request(:post, "http://birdnik.test/preloads")
      .with(body: hash_including(callback_url: api_external_checklists_url)).to_return(status: 202)

    login_as_admin
    with_birdnik_url { post :preload, xhr: true }

    assert_response :accepted
    assert_requested stub
  end

  test "preload reports Birdnik failure" do
    stub_request(:post, "http://birdnik.test/preloads").to_return(status: 503)

    login_as_admin
    with_birdnik_url { post :preload, xhr: true }

    assert_response :bad_gateway
    assert_equal "Birdnik responded with 503.", response.parsed_body["message"]
  end

  test "preload reports missing configuration" do
    login_as_admin
    with_birdnik_url(nil) { post :preload, xhr: true }

    assert_response :bad_gateway
  end

  test "preload without JS redirects back with notice" do
    stub_request(:post, "http://birdnik.test/preloads").to_return(status: 202)

    login_as_admin
    with_birdnik_url { post :preload }

    assert_redirected_to imports_path
    assert_equal "Preload requested.", flash[:notice]
  end

  test "user cannot request preload" do
    assert_raise(ActionController::RoutingError) { post :preload }
  end

  test "rows are marked for live status updates" do
    checklist = create(:external_checklist)

    login_as_admin
    get :index

    assert_select "form[data-external-checklists-import]"
    assert_select "tr[data-external-checklist-id=?]", checklist.id.to_s do
      assert_select "td[data-external-checklist-status] .checklist-status-pending", "pending" do
        assert_select ".fas.fa-clock[aria-hidden=true]"
      end
      assert_select "td[data-external-checklist-locus] select.locus_select"
    end
  end

  test "import via XHR responds with message" do
    create(:external_checklist, locus: Locus.find_by!(slug: "brovary"))
    stub_request(:post, "http://birdnik.test/fetches").to_return(status: 202)

    login_as_admin
    with_birdnik_url { post :import, xhr: true }

    assert_response :success
    assert_equal "Import of 1 checklists requested.", response.parsed_body["message"]
  end

  test "failed import via XHR responds with error" do
    create(:external_checklist, locus: Locus.find_by!(slug: "brovary"))
    stub_request(:post, "http://birdnik.test/fetches").to_return(status: 503)

    login_as_admin
    with_birdnik_url { post :import, xhr: true }

    assert_response :bad_gateway
    assert_equal "Import request failed: Birdnik responded with 503.", response.parsed_body["message"]
  end

  test "import permits only locus selections" do
    checklist = create(:external_checklist)
    original = ActionController::Parameters.action_on_unpermitted_parameters
    ActionController::Parameters.action_on_unpermitted_parameters = :raise

    login_as_admin
    post :import, params: { commit: "Import", authenticity_token: "token", c: { checklist.id => { locus_id: "" } } }

    assert_redirected_to imports_path
  ensure
    ActionController::Parameters.action_on_unpermitted_parameters = original
  end

  test "shows when checklists were never preloaded" do
    login_as_admin
    get :index

    assert_select "p", /Last preloaded at:\s+never/
  end

  test "shows last preload time" do
    original = Rails.cache
    Rails.cache = ActiveSupport::Cache::MemoryStore.new
    time = Time.zone.parse("2026-09-24 07:15")
    travel_to(time) { ExternalChecklist.record_preload }

    login_as_admin
    get :index

    assert_select "p", /Last preloaded at:\s+#{Regexp.escape(time.to_s)}/
  ensure
    Rails.cache = original
  end
end
