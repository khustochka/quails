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

  def assert_sorts_in_place(path_helper, sorts, **params)
    expected = sorts.index_with do |sort|
      visit public_send(path_helper, sort: sort, **params)
      rendered_list
    end

    visit public_send(path_helper, **params)
    page.execute_script("window.notReloaded = true")

    expected.each do |sort, list|
      find("a[data-sort-value='#{sort}']").click
      assert_selector "a.sort-current[data-sort-value='#{sort}']"
      assert_equal list, rendered_list, "sort=#{sort.inspect}"
      assert_current_path public_send(path_helper, sort: sort, **params)
    end

    assert page.evaluate_script("window.notReloaded")
  end

  test "basic list sorts in place to match the server-rendered order" do
    assert_sorts_in_place(:lifelist_path, ["taxonomy", nil])
  end

  test "full view sorts in place to match the server-rendered order" do
    assert_sorts_in_place(:lifelist_path, ["taxonomy", "last", "count", nil], full: true)
  end

  test "a full view sort expands the list sorted in place, keeping the filters" do
    visit list_path(year: 2010, sort: :last)
    expected = rendered_list

    visit list_path(year: 2010)
    page.execute_script("window.notReloaded = true")

    find("a[data-lifelist-expand][data-sort-value='last']").click
    assert_selector ".lifelist-full a.sort-current[data-sort-value='last']:focus"
    assert_current_path list_path(year: 2010, sort: :last, full: true)
    assert_equal expected, rendered_list
    assert_no_selector "a[data-lifelist-expand]"
    assert_selector ".lifelist-filters a[href='#{lifelist_path(sort: :last, full: true)}']"
    assert_selector "[data-lifelist-status]", text: I18n.t("lifelist.list.status.sorted", locale: :uk).sub("%{column}", I18n.t("lifelist.list.columns.last_seen", locale: :uk)), visible: :all

    find("a[data-sort-value='count']").click
    assert_selector "a.sort-current[data-sort-value='count']"
    assert_current_path list_path(year: 2010, sort: :count, full: true)
    assert page.evaluate_script("window.notReloaded")
  end

  test "expanding keeps the column labels in place" do
    size = page.current_window.size
    page.current_window.resize_to(390, 500)
    visit lifelist_path
    header_top = "document.querySelector('.lifelist-columns').getBoundingClientRect().top"
    page.execute_script("document.querySelector('.lifelist-columns').scrollIntoView()")
    before = page.evaluate_script(header_top)

    find("a[data-lifelist-expand][data-sort-value='last']").click
    assert_selector ".lifelist-full"
    assert_in_delta before, page.evaluate_script(header_top), 1
  ensure
    page.current_window.resize_to(*size) if size
  end

  test "back from the full view restores the basic list" do
    visit lifelist_path
    find("a[data-lifelist-expand][data-sort-value='count']").click
    assert_selector ".lifelist-full"

    page.go_back
    assert_no_selector ".lifelist-full"
    assert_selector "a[data-lifelist-expand]"
  end
end
