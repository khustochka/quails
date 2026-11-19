# frozen_string_literal: true

require "test_helper"

class LifelistBasicTest < ActionController::TestCase
  tests LifelistController

  setup do
    @obs = [
      create(:observation, taxon: taxa(:pasdom), card: create(:card, observ_date: "2010-06-20", locus: loci(:nyc))),
      create(:observation, taxon: taxa(:jyntor), card: create(:card, observ_date: "2010-06-18", locus: loci(:nyc))),
      create(:observation, taxon: taxa(:bomgar), card: create(:card, observ_date: "2009-06-18", locus: loci(:nyc))),
      create(:observation, taxon: taxa(:saxola), card: create(:card, observ_date: "2007-07-18")),
      create(:observation, taxon: taxa(:hirrus), card: create(:card, observ_date: "2009-08-09", locus: loci(:kyiv))),
    ]
  end

  test "show lifelist ordered by taxonomy" do
    get :basic, params: { sort: "taxonomy" }
    assert_response :success
    assert_select ".lifelist-page" do
      assert_select "h3"
      assert_select "a[href='#{lifelist_path}']"
      assert_select "a[aria-current][href='#{url_for(sort: :taxonomy, only_path: true)}']"
    end
  end

  test "lifers in date order have numbered anchors" do
    get :basic
    assert_select "li#lifer-5", text: /#{@obs[0].species.name_en}/
    assert_select "li#lifer-1", text: /#{@obs[3].species.name_en}/
  end

  test "lifers in taxonomy order have no numbered anchors" do
    get :basic, params: { sort: "taxonomy" }
    assert_select "li[id^=lifer-]", false
  end

  test "lifelist fails on invalid sort option" do
    assert_raise ActionController::RoutingError do
      get :basic, params: { sort: "by_moon_phase" }
    end
  end

  test "admin sees card links next to lifer dates" do
    login_as_admin
    get :basic
    assert_response :success
    assert_select ".lifer-place a[href='#{card_path(@obs.first.card)}']"
  end

  test "visitor does not see card links" do
    get :basic
    assert_response :success
    assert_select ".lifer-place a[href='#{card_path(@obs.first.card)}']", false
  end

  test "show default lifelist" do
    get :basic
    assert_response :success
    assert_select ".lifelist-page" do
      assert_select "a[aria-current][href='#{lifelist_path}']"
      assert_select "a[href='#{url_for(sort: :taxonomy, only_path: true)}']"
    end
  end

  test "date-sorted lifelist groups species under a heading per year" do
    get :basic, params: { locale: "en" }
    assert_response :success
    assert_select ".lifelist-page" do
      assert_select "h2", text: I18n.t("lifelist.by_date.seen_in.first", year: 2010, locale: "en")
      assert_select "h2", text: I18n.t("lifelist.by_date.seen_in.first", year: 2009, locale: "en")
      assert_select "h2", text: I18n.t("lifelist.by_date.seen_in.first", year: 2007, locale: "en")
    end
    # Anchors match the scheme the stats page links to.
    assert_select "h2#first_seen_2010"
    assert_select "h2#first_seen_2009"
    assert_select "h2#first_seen_2007"
  end

  test "date-sorted lifelist numbers species continuously across years" do
    get :basic
    assert_response :success
    # Numbering counts down from the total across all year sections.
    assert_select ".lifelist-entries li" do |items|
      assert_equal (1..5).to_a.reverse, items.map { |li| li["value"].to_i }
    end
  end

  test "show year list by date" do
    get :basic, params: { year: 2009 }
    assert_response :success
    lifers = assigns(:lifelist)
    assert_equal [2009], lifers.to_a.map { |s| s.first_seen.observ_date.year }.uniq
    assert_select ".lifelist-page" do
      assert_select "h5", false # should not show "First time seen in..."
      assert_select "a[aria-current][href='#{list_path(year: 2009)}']"
      assert_select "a[href='#{url_for(sort: :taxonomy, year: 2009, only_path: true)}']"
    end
  end

  test "show year list by taxonomy" do
    get :basic, params: { sort: "taxonomy", year: 2009 }
    assert_response :success
    lifers = assigns(:lifelist)
    assert_equal [2009], lifers.to_a.map { |s| s.first_seen.observ_date.year }.uniq
    assert_select ".lifelist-page" do
      assert_select "h3" # should show order/family headings
      assert_select "a[href='#{list_path(year: 2009)}']"
      assert_select "a[aria-current][href='#{url_for(sort: :taxonomy, year: 2009, only_path: true)}']"
    end
  end

  test "show lifelist filtered by super location" do
    get :basic, params: { locus: "ukraine" }
    lifers = assigns(:lifelist)
    assert_equal 2, lifers.size
  end

  test "show lifelist filtered by month" do
    get :basic, params: { month: 8, locale: "en" }
    assert_response :success
    # Only hirrus was first seen in August.
    assert_equal ["hirrus"], assigns(:lifelist).to_a.map { |s| s.species.code }
    assert_select "h1", text: "August List"
  end

  test "month filter combines with year and locus" do
    get :basic, params: { month: 6, year: 2010, locus: "usa", locale: "en" }
    assert_response :success
    assert_equal %w(jyntor pasdom), assigns(:lifelist).to_a.map { |s| s.species.code }.sort
    # Year and month share one phrase, rather than the year being appended.
    assert_select "h1", text: "June 2010 List (USA)"
  end

  test "month filter narrows the year options" do
    get :basic, params: { month: 8 }
    assert_response :success
    # August observations exist only in 2009.
    assert_select ".lifelist-filters" do
      assert_select "a[href='#{url_for(month: 8, year: 2009, only_path: true)}']"
      assert_select "a[href='#{url_for(month: 8, year: 2010, only_path: true)}']", false
    end
  end

  test "current month renders as plain text, others as links" do
    get :basic, params: { month: 6, locale: "en" }
    assert_response :success
    assert_select ".lifelist-filters" do
      assert_select "a[href='#{url_for(month: 7, only_path: true)}']", text: "Jul"
      assert_select "a[href='#{url_for(month: 6, only_path: true)}']", false
    end
  end

  test "region filter shows countries directly and other public loci behind a disclosure" do
    get :basic, params: { locale: "en" }
    assert_response :success
    assert_select ".lifelist-filters" do
      # Countries are always visible.
      assert_select "details a[href='#{list_path(locus: "ukraine")}']", false
      assert_select "a[href='#{list_path(locus: "ukraine")}']", text: "Ukraine"
      # Publicly indexed non-countries are inside the disclosure, collapsed.
      assert_select "details:not([open])" do
        assert_select "a[href='#{list_path(locus: "kiev_obl")}']", text: "Kyiv oblast"
        assert_select "a[href='#{list_path(locus: "brovary")}']", text: "Brovary"
      end
      # Loci without a public index are not offered at all.
      assert_select "a[href='#{list_path(locus: "new_york")}']", false
    end
  end

  test "region disclosure stays open when one of its regions is the active filter" do
    get :basic, params: { locus: "brovary", locale: "en" }
    assert_response :success
    assert_select ".lifelist-filters details[open]" do
      # The active option renders as plain text rather than a link.
      assert_select "span", text: "Brovary"
    end
  end

  test "region disclosure is closed when a country is the active filter" do
    get :basic, params: { locus: "ukraine" }
    assert_response :success
    assert_select ".lifelist-filters details:not([open])"
  end

  test "country filter titles the list as a country list" do
    get :basic, params: { locus: "ukraine", locale: "uk" }
    assert_response :success
    assert_select "h1", text: I18n.t("lifelist.title.countrylist", country: "Україна", locale: "uk")
  end

  test "non-country filter titles the list as a location list" do
    get :basic, params: { locus: "kiev_obl", locale: "uk" }
    assert_response :success
    assert_select "h1", text: I18n.t("lifelist.title.locationlist", location: "Київська обл.", locale: "uk")
  end

  test "every sort shows first seen, last seen and encounter count" do
    [nil, "taxonomy", "last", "count"].each do |sort|
      get :basic, params: { sort: sort, locale: "en" }.compact
      assert_response :success
      ["First seen", "Last seen", "Encounters"].each do |label|
        assert_select ".lifelist-columns li", text: label
        assert_select ".lifelist-entries li:first-child span", text: "#{label}:"
      end
      entries = css_select(".lifelist-entries > li").size
      assert_select ".lifelist-entries .lifer-place", entries * 2
      assert_select ".lifelist-entries .lifer-count strong", entries
    end
  end

  test "empty lifelist has no column labels" do
    get :basic, params: { month: 1 }
    assert_select ".lifelist-columns", false
  end

  test "column labels sort the list and keep the other filters" do
    get :basic, params: { month: 6, year: 2010, locale: "en" }
    assert_response :success
    assert_select ".lifelist-columns" do
      assert_select ".sort-current", "First seen"
      assert_select ".sort-current .fa-caret-down"
      assert_select "a.sort-link .fa-sort", 3
      assert_select "a[href=?]", list_path(month: 6, year: 2010, sort: :taxonomy), text: "Taxonomy"
      assert_select "a[href=?]", list_path(month: 6, year: 2010, sort: :last), text: "Last seen"
      assert_select "a[href=?]", list_path(month: 6, year: 2010, sort: :count), text: "Encounters"
    end
    assert_select ".lifelist-filters a[href*='sort=']", false
  end

  test "lifelist ordered by last seen shows the latest encounter of each species" do
    later = create(:observation, taxon: taxa(:bomgar), card: create(:card, observ_date: "2011-03-05", locus: loci(:kyiv)))
    get :basic, params: { sort: "last", locale: "en" }
    assert_response :success
    assert_equal later.id, assigns(:lifelist).first.last_seen.id
    assert_select "h2", text: I18n.t("lifelist.by_date.seen_in.last", year: 2011, locale: "en")
    assert_select "h2", text: I18n.t("lifelist.by_date.seen_in.first", year: 2011, locale: "en"), count: 0
  end

  test "lifelist ordered by count shows the number of encounters" do
    create(:observation, taxon: taxa(:bomgar), card: create(:card, observ_date: "2011-03-05"))
    get :basic, params: { sort: "count" }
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

  test "empty month list is a soft 404" do
    get :basic, params: { month: 1 }
    assert_response :not_found
    assert_select "li", I18n.t("lifelist.basic.no_species")
  end

  test "lifelist fails on out of range month" do
    assert_raise ActionController::RoutingError do
      get :basic, params: { month: 13 }
    end
  end

  test "not allowed locus fails" do
    assert_raise(ActiveRecord::RecordNotFound) { get :basic, params: { locus: "sumy_obl" } }
    # assert_response :not_found
  end

  test "private locus is hidden from a visitor" do
    locus = create(:locus, slug: "secret_patch", parent: loci(:brovary), private_loc: true)
    create(:observation, taxon: taxa(:pasdom), card: create(:card, observ_date: "2010-06-20", locus: locus))

    assert_raise(ActiveRecord::RecordNotFound) { get :basic, params: { locus: "secret_patch" } }
  end

  test "private locus is shown to admin" do
    locus = create(:locus, slug: "secret_patch", parent: loci(:brovary), private_loc: true)
    create(:observation, taxon: taxa(:pasdom), card: create(:card, observ_date: "2010-06-20", locus: locus))
    login_as_admin

    get :basic, params: { locus: "secret_patch" }
    assert_response :success
  end

  test "non-private locus without a public index is shown to a visitor" do
    # new_york has no public_index, so it is not offered in the filters, but it
    # is public and remains reachable by URL.
    get :basic, params: { locus: "new_york" }
    assert_response :success
  end

  test "hardcoded country with no locus row renders an empty placeholder page" do
    # Canada is a hardcoded country (has a lifelist title) but has no Locus fixture.
    get :basic, params: { locus: "canada", locale: "en" }
    assert_response :success
    assert_kind_of PlaceholderCountry, assigns(:lifelist).locus
    assert_empty assigns(:lifelist).to_a
    assert_select "h1", text: "Canada List"
    assert_select "li", I18n.t("lifelist.basic.no_species")
  end

  test "hardcoded country does not fall back to the unfiltered global list" do
    # A missing locus row must yield an empty list, not every species.
    get :basic, params: { locus: "poland" }
    assert_empty assigns(:lifelist).to_a
  end

  test "lifelist links filter out invalid parameters" do
    get :basic, params: { sort: "taxonomy", year: 2009, zzz: "ooo" }
    assert_response :success
    assert_select ".lifelist-page" do
      assert_select "a[href='#{list_path(year: 2009)}']"
      assert_select "a[aria-current][href='#{url_for(sort: :taxonomy, year: 2009, only_path: true)}']"
      assert_select "a[href='#{url_for(sort: :taxonomy, year: 2010, only_path: true)}']"
    end
  end

  test "base lifelist renders on an empty database" do
    Observation.destroy_all
    Card.delete_all
    Locus.delete_all
    get :basic
    assert_response :success
    assert_select "li", I18n.t("lifelist.basic.no_species")
  end

  test "hardcoded country lifelist renders on an empty database" do
    Observation.destroy_all
    Card.delete_all
    Locus.delete_all
    get :basic, params: { locus: "canada" }
    assert_response :success
    assert_kind_of PlaceholderCountry, assigns(:lifelist).locus
  end

  test "empty lifelist shows no list" do
    get :basic, params: { year: 1899 }
    assert_response :not_found
    assert_select ".lifelist-page" do
      assert_select "ol", false
      assert_select "li", I18n.t("lifelist.basic.no_species"), "No proper message found (saying no species in the list)"
    end
  end

  test "exclude_heard_only drops species that were only heard" do
    create(:observation, taxon: taxa(:larheu),
      card: create(:card, observ_date: "2011-05-05"), voice: true)
    get :basic, params: { exclude_heard_only: "true" }
    assert_response :success
    assert_not_includes assigns(:lifelist).map { |l| l.species.id }, taxa(:larheu).species.id
    assert_equal 5, assigns(:lifelist).size
  end

  test "motorless keeps only species seen on motorless cards" do
    create(:observation, taxon: taxa(:larheu),
      card: create(:card, observ_date: "2011-05-05", motorless: true))
    get :basic, params: { motorless: "true" }
    assert_response :success
    assert_equal [taxa(:larheu).species.id], assigns(:lifelist).map { |l| l.species.id }
  end

  test "a boolean filter accepts 1 as a legacy alias for true" do
    create(:observation, taxon: taxa(:larheu),
      card: create(:card, observ_date: "2011-05-05", motorless: true))
    get :basic, params: { motorless: "1" }
    assert_response :success
    assert_equal [taxa(:larheu).species.id], assigns(:lifelist).map { |l| l.species.id }
  end

  test "boolean filters combine with the other facets" do
    create(:observation, taxon: taxa(:larheu),
      card: create(:card, observ_date: "2011-05-05", motorless: true))
    create(:observation, taxon: taxa(:motfel),
      card: create(:card, observ_date: "2012-05-05", motorless: true))
    get :basic, params: { motorless: "true", year: 2011 }
    assert_response :success
    assert_equal [taxa(:larheu).species.id], assigns(:lifelist).map { |l| l.species.id }
  end

  test "an active boolean filter links back to its own removal" do
    create(:observation, taxon: taxa(:larheu),
      card: create(:card, observ_date: "2011-05-05", motorless: true))
    get :basic, params: { motorless: "true" }
    assert_response :success
    assert_select ".lifelist-filters" do
      assert_select "a.toggle-on[href='#{lifelist_path}']"
      assert_select "a[href='#{url_for(motorless: "true", exclude_heard_only: "true", only_path: true)}']"
    end
  end

  test "an inactive boolean filter links to turning it on" do
    get :basic
    assert_response :success
    assert_select ".lifelist-filters" do
      assert_select "a[href='#{url_for(motorless: "true", only_path: true)}']"
      assert_select "a.toggle-on", false
    end
  end

  test "boolean filters render a checkbox marker that is checked only when on" do
    create(:observation, taxon: taxa(:larheu),
      card: create(:card, observ_date: "2011-05-05", motorless: true))
    get :basic, params: { motorless: "true" }
    assert_response :success
    assert_select ".lifelist-filters" do
      # Both toggles carry the box; only the active one carries the checkmark.
      assert_select "a.filter-toggle svg.toggle-marker[aria-hidden=true]", 2
      assert_select "a.filter-toggle svg path", 1
      assert_select "a.toggle-on svg path", 1
    end
  end

  test "boolean filters appear in the page title" do
    create(:observation, taxon: taxa(:larheu),
      card: create(:card, observ_date: "2011-05-05", motorless: true))
    get :basic, params: { motorless: "true", exclude_heard_only: "true", locale: "en" }
    assert_response :success
    assert_select "h1", text: /Motorless.*Seen/
  end

  test "a boolean filter that matches nothing is a soft 404" do
    get :basic, params: { motorless: "true" }
    assert_response :not_found
    assert_select "li", I18n.t("lifelist.basic.no_species")
  end

  test "an unrecognised boolean filter value leaves the filter off" do
    create(:observation, taxon: taxa(:larheu),
      card: create(:card, observ_date: "2011-05-05", motorless: true))
    get :basic
    unfiltered = assigns(:lifelist).map { |l| l.species.id }.sort

    ["false", "0", "yes", ""].each do |value|
      get :basic, params: { motorless: value }
      assert_response :success, "motorless=#{value.inspect} should render the unfiltered list"
      assert_equal unfiltered, assigns(:lifelist).map { |l| l.species.id }.sort,
        "motorless=#{value.inspect} should not filter"
    end
  end

  test "an unrecognised boolean filter value is dropped from generated links" do
    get :basic, params: { motorless: "false" }
    assert_response :success
    assert_select ".lifelist-filters" do
      assert_select "a.toggle-on", false
      assert_select "a[href='#{url_for(motorless: "true", only_path: true)}']"
    end
  end
end
