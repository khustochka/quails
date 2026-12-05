# frozen_string_literal: true

require "test_helper"

class LifelistFullTest < ActionController::TestCase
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

  test "every sort shows first seen, last seen and encounter count" do
    [nil, "taxonomy", "last", "count"].each do |sort|
      get :show, params: { full: "true", sort: sort, locale: "en" }.compact
      assert_response :success
      assert_kind_of Lifelist::Advanced, assigns(:lifelist)
      assert_select ".lifelist-full"
      ["First seen", "Last seen", "Encounters"].each do |label|
        assert_select ".lifelist-columns li", text: label
        assert_select ".lifelist-entries li:first-child span", text: "#{label}:"
      end
      entries = css_select(".lifelist-entries > li").size
      assert_select ".lifelist-entries .lifer-place", entries * 2
      assert_select ".lifelist-entries .lifer-count strong", entries
      assert_select ".lifelist-columns a[data-lifelist-expand]", false
    end
  end

  test "basic list loads first encounters only" do
    get :show
    assert_kind_of Lifelist::FirstSeen, assigns(:lifelist)
  end

  test "last and count sorts turn on the full view" do
    ["last", "count"].each do |sort|
      get :show, params: { sort: sort }
      assert_kind_of Lifelist::Advanced, assigns(:lifelist)
      assert_select ".lifelist-full"
    end
  end

  test "an unrecognised full value leaves the full view off" do
    get :show, params: { full: "false" }
    assert_kind_of Lifelist::FirstSeen, assigns(:lifelist)
  end

  test "links keep the full view" do
    get :show, params: { full: "1", month: 6, year: 2010, locale: "en" }
    assert_response :success
    assert_select ".lifelist-columns" do
      assert_select ".sort-current", "First seen"
      assert_select "a.sort-link .fa-sort", 3
      assert_select "a[href=?]", list_path(full: true, month: 6, year: 2010, sort: :taxonomy), text: "Taxonomy"
      assert_select "a[href=?]", list_path(full: true, month: 6, year: 2010, sort: :last), text: "Last seen"
      assert_select "a[href=?]", list_path(full: true, month: 6, year: 2010, sort: :count), text: "Encounters"
    end
    assert_select ".lifelist-filters a[href=?]", list_path(full: true, month: 7, year: 2010)
    assert_select ".lifelist-filters a.advanced[href=?]", winter_list_path(full: true)
  end

  test "lifelist ordered by last seen shows the latest encounter of each species" do
    later = create(:observation, taxon: taxa(:bomgar), card: create(:card, observ_date: "2011-03-05", locus: loci(:kyiv)))
    get :show, params: { sort: "last", locale: "en" }
    assert_response :success
    assert_equal later.id, assigns(:lifelist).first.last_seen.id
    assert_select "h2", text: I18n.t("lifelist.by_date.seen_in.last", year: 2011, locale: "en")
    assert_select "h2", text: I18n.t("lifelist.by_date.seen_in.first", year: 2011, locale: "en"), count: 0
  end

  test "lifelist ordered by count shows the number of encounters" do
    create(:observation, taxon: taxa(:bomgar), card: create(:card, observ_date: "2011-03-05"))
    get :show, params: { sort: "count" }
    assert_response :success
    assert_equal [taxa(:bomgar).species.id, 2], [assigns(:lifelist).first.species.id, assigns(:lifelist).first.obs_count]
    assert_select ".lifelist-entries li" do |items|
      assert_equal (1..5).to_a, items.map { |li| li["value"].to_i }
    end
    # Ties fall back to taxonomic order.
    tied = assigns(:lifelist).to_a.drop(1).map { |lifer| lifer.species.index_num }
    assert_equal tied.sort, tied
    assert_select ".lifelist-entries li:first-child .lifer-count strong", "2"
    assert_select "section h2", false
  end

  test "day narrows the list and shares the title phrase" do
    get :show, params: { full: "true", month: 6, day: 20, year: 2010, locale: "en" }
    assert_response :success
    assert_equal ["pasdom"], assigns(:lifelist).map { |l| l.species.code }
    assert_select "h1", text: "20 June 2010 List"
  end

  test "month filter drops the day" do
    get :show, params: { full: "true", month: 6, day: 20 }
    assert_select ".lifelist-filters a[href=?]", list_path(full: true, month: 7)
  end

  test "lifelist fails on out of range day" do
    assert_raise(ActionController::RoutingError) { get :show, params: { month: 6, day: 32 } }
  end

  test "fragment request renders only the list" do
    request.headers["X-Lifelist-Fragment"] = "1"
    get :show, params: { full: "true" }
    assert_response :success
    assert_select "[data-lifelist-sortable].lifelist-full"
    assert_select ".lifelist-filters", false
    assert_select "h1", false
    assert_includes response.headers["Vary"], "X-Lifelist-Fragment"
  end

  test "full page response varies by the fragment header" do
    get :show
    assert_includes response.headers["Vary"], "X-Lifelist-Fragment"
  end

  test "full view is not indexed" do
    get :show, params: { full: "true" }
    assert_select "meta[name=robots][content=NOINDEX]"
  end

  test "do not include hidden observations into public lifelist" do
    create(:observation, taxon: taxa(:larheu), card: create(:card), hidden: true)
    get :show, params: { full: "true" }
    assert_equal 5, assigns(:lifelist).size
  end

  test "include hidden observations into lifelist for admin" do
    create(:observation, taxon: taxa(:larheu), card: create(:card), hidden: true)
    login_as_admin
    get :show, params: { full: "true" }
    assert_equal 6, assigns(:lifelist).size
  end
end
