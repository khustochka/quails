# frozen_string_literal: true

require "application_system_test_case"

class JSLifelistTest < ApplicationSystemTestCase
  setup do
    create(:observation, taxon: taxa(:pasdom), card: create(:card, observ_date: "2010-06-20", locus: loci(:nyc)))
    create(:observation, taxon: taxa(:jyntor), card: create(:card, observ_date: "2010-06-18", locus: loci(:nyc)))
    create(:observation, taxon: taxa(:bomgar), card: create(:card, observ_date: "2009-06-18", locus: loci(:nyc)))
    create(:observation, taxon: taxa(:bomgar), card: create(:card, observ_date: "2011-03-05", locus: loci(:kyiv)))
    create(:observation, taxon: taxa(:saxola), card: create(:card, observ_date: "2007-07-18"))
  end

  # Headings and numbered rows as rendered, in document order.
  def rendered_list
    page.evaluate_script(<<~JS)
      [...document.querySelectorAll("[data-lifelist-sortable] > :is(section, ol) :is(h2, h3, li)")]
        .map((el) => el.tagName === "LI" ? `${el.value}. ${el.querySelector(".sp_link").textContent}` : el.textContent.trim())
    JS
  end

  test "sorting in place matches the server-rendered order" do
    expected = ["taxonomy", "last", "count", nil].index_with do |sort|
      visit lifelist_path(sort: sort)
      rendered_list
    end

    visit lifelist_path
    page.execute_script("window.notReloaded = true")

    expected.each do |sort, list|
      find("a[data-sort-value='#{sort}']").click
      assert_selector "a.sort-current[data-sort-value='#{sort}']"
      assert_equal list, rendered_list, "sort=#{sort.inspect}"
      assert_current_path lifelist_path(sort: sort)
    end

    assert page.evaluate_script("window.notReloaded")
  end

  test "filter links follow the sort, and back restores the previous one" do
    visit lifelist_path
    find("a[data-sort-value='count']").click
    assert_selector ".lifelist-filters a[href='#{list_path(year: 2010, sort: :count)}']"

    page.go_back
    assert_selector "a.sort-current[data-sort-value='']"
    assert_selector ".lifelist-filters a[href='#{list_path(year: 2010)}']"
  end
end
