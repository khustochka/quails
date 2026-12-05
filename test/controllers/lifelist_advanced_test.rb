# frozen_string_literal: true

require "test_helper"

class LifelistAdvancedTest < ActionController::TestCase
  tests LifelistController

  setup do
    @obs = [
      create(:observation, taxon: taxa(:pasdom), card: create(:card, observ_date: "2010-06-20", locus: loci(:nyc))),
      create(:observation, taxon: taxa(:hirrus), card: create(:card, observ_date: "2010-06-18", locus: loci(:nyc))),
      create(:observation, taxon: taxa(:bomgar), card: create(:card, observ_date: "2009-06-18", locus: loci(:nyc))),
      create(:observation, taxon: taxa(:saxola), card: create(:card, observ_date: "2007-07-18"), voice: true),
      create(:observation, taxon: taxa(:jyntor), card: create(:card, observ_date: "2009-08-09", locus: loci(:brovary))),
    ]
  end

  test "show Advanced Lifelist" do
    get :advanced
    assert_response :success
  end

  test "every sort shows first seen, last seen and encounter count" do
    [nil, "taxonomy", "last", "count"].each do |sort|
      get :advanced, params: { sort: sort, locale: "en" }.compact
      assert_response :success
      assert_select ".lifelist-full"
      ["First seen", "Last seen", "Encounters"].each do |label|
        assert_select ".lifelist-columns li", text: label
        assert_select ".lifelist-entries li:first-child span", text: "#{label}:"
      end
      entries = css_select(".lifelist-entries > li").size
      assert_select ".lifelist-entries .lifer-place", entries * 2
      assert_select ".lifelist-entries .lifer-count strong", entries
    end
  end

  test "column labels sort the list and keep the other filters" do
    get :advanced, params: { month: 6, year: 2010, locale: "en" }
    assert_response :success
    assert_select ".lifelist-columns" do
      assert_select ".sort-current", "First seen"
      assert_select "a.sort-link .fa-sort", 3
      assert_select "a[href=?]", advanced_list_path(month: 6, year: 2010, sort: :taxonomy), text: "Taxonomy"
      assert_select "a[href=?]", advanced_list_path(month: 6, year: 2010, sort: :last), text: "Last seen"
      assert_select "a[href=?]", advanced_list_path(month: 6, year: 2010, sort: :count), text: "Encounters"
    end
    assert_select ".lifelist-filters a[href*='sort=']", false
  end

  test "has no links to the basic or winter list" do
    get :advanced
    assert_select "a.advanced", false
  end

  test "month filter drops the day" do
    get :advanced, params: { month: 6, day: 20 }
    assert_select ".lifelist-filters a[href=?]", advanced_list_path(month: 7)
  end

  test "show lifelist ordered by taxonomy" do
    get :advanced, params: { sort: "taxonomy" }
    assert_response :success
    assert_select ".lifelist-page h3"
    assert_select "a[aria-current][href=?]", advanced_list_path(sort: :taxonomy)
  end

  test "lifelist ordered by last seen shows the latest encounter of each species" do
    later = create(:observation, taxon: taxa(:bomgar), card: create(:card, observ_date: "2011-03-05", locus: loci(:kyiv)))
    get :advanced, params: { sort: "last", locale: "en" }
    assert_response :success
    assert_equal later.id, assigns(:lifelist).first.last_seen.id
    assert_select "h2", text: I18n.t("lifelist.by_date.seen_in.last", year: 2011, locale: "en")
    assert_select "h2", text: I18n.t("lifelist.by_date.seen_in.first", year: 2011, locale: "en"), count: 0
  end

  test "lifelist ordered by count shows the number of encounters" do
    create(:observation, taxon: taxa(:bomgar), card: create(:card, observ_date: "2011-03-05"))
    get :advanced, params: { sort: "count" }
    assert_response :success
    assert_equal [taxa(:bomgar).species.id, 2], [assigns(:lifelist).first.species.id, assigns(:lifelist).first.obs_count]
    assert_select ".lifelist-entries li" do |items|
      assert_equal (1..5).to_a, items.map { |li| li["value"].to_i }
    end
    # Ties fall back to taxonomic order.
    tied = assigns(:lifelist).to_a.drop(1).map { |lifer| lifer.species.index_num }
    assert_equal tied.sort, tied
    assert_select ".lifelist-entries li:first-child .lifer-count strong", "2"
    assert_select "section h2[id^=first_seen]", false
  end

  test "show year list by count" do
    get :advanced, params: { sort: "count", year: 2009 }
    assert_response :success
    assert_select "section h2", false
  end

  test "legacy taxonomy sort value is a bad request" do
    get :advanced, params: { sort: "class" }
    assert_response :bad_request
  end

  test "year and month share one title phrase" do
    get :advanced, params: { month: 6, year: 2010, locale: "en" }
    assert_response :success
    assert_select "h1", text: "June 2010 List"
  end

  test "year, month and day share one title phrase" do
    get :advanced, params: { month: 6, day: 20, year: 2010, locale: "en" }
    assert_response :success
    assert_select "h1", text: "20 June 2010 List"
  end

  test "show location list" do
    get :advanced, params: { locus: "usa" }
    assert_response :success
    lifers = assigns(:lifelist)
    assert_equal 3, lifers.size
  end

  test "private locus is hidden from a visitor" do
    locus = create(:locus, slug: "secret_patch", parent: loci(:brovary), private_loc: true)
    create(:observation, taxon: taxa(:pasdom), card: create(:card, observ_date: "2010-06-20", locus: locus))

    assert_raise(ActiveRecord::RecordNotFound) { get :advanced, params: { locus: "secret_patch" } }
  end

  test "private locus is shown to admin" do
    locus = create(:locus, slug: "secret_patch", parent: loci(:brovary), private_loc: true)
    create(:observation, taxon: taxa(:pasdom), card: create(:card, observ_date: "2010-06-20", locus: locus))
    login_as_admin

    get :advanced, params: { locus: "secret_patch" }
    assert_response :success
  end

  test "non-private locus without a public index is shown to a visitor" do
    # new_york is not offered in the filters (no public_index) but is public.
    get :advanced, params: { locus: "new_york" }
    assert_response :success
  end

  test "reject invalid param with bad request" do
    get :advanced, params: { year: "885186414" }
    assert_response :bad_request
    assert_not_empty response.body, "400 response should render the error page, not an empty body"
  end

  test "reject multiple invalid params without double render" do
    get :advanced, params: { locus: "usa", month: "885186414", sort: "last", year: "328396057" }
    assert_response :bad_request
  end

  test "show lifelist filtered by year and location" do
    get :advanced, params: { locus: "usa", year: 2009 }
    assert_response :success
    lifers = assigns(:lifelist)
    assert_equal 1, lifers.size
    assert_equal [2009], lifers.map { |s| s.first_seen.observ_date.year }.uniq
  end

  test "lifelist should show correct link to localized page (including filters)" do
    get :advanced, params: { locus: "usa", year: 2009 }
    assert_response :success
    assert_select ".translated a[href='#{advanced_list_path(locus: "usa", year: 2009, locale: :en)}']"
  end

  test "show lifelist with only seen species" do
    get :advanced, params: { exclude_heard_only: true }
    assert_response :success
    assert_select "a", { text: taxa(:saxola).species.name, count: 0 }, "Heard only species should not be shown"
  end

  test "a boolean filter set to false does not enable it" do
    get :advanced, params: { exclude_heard_only: "false" }
    assert_response :success
    assert_select "a", { text: taxa(:saxola).species.name, count: 1 },
      "Heard only species should still be shown when the filter is off"
  end

  test "empty lifelist renders the page with 404" do
    get :advanced, params: { year: 1899 }
    assert_response :not_found
    assert_select ".lifelist-empty li", I18n.t("lifelist.basic.no_species")
  end

  test "empty lifelist ordered by count renders the page with 404" do
    get :advanced, params: { year: 1899, sort: "count" }
    assert_response :not_found
  end

  test "do not include hidden observations into public lifelist" do
    create(:observation, taxon: taxa(:larheu), card: create(:card), hidden: true)
    get :advanced
    assert_response :success
    lifers = assigns(:lifelist)
    assert_equal 5, lifers.size
  end

  test "include hidden observations into lifelist for admin" do
    create(:observation, taxon: taxa(:larheu), card: create(:card), hidden: true)
    login_as_admin
    get :advanced
    assert_response :success
    lifers = assigns(:lifelist)
    assert_equal 6, lifers.size
  end
end
