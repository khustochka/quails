# frozen_string_literal: true

module LifelistHelper
  # Lifelist filter bar (app2 layout). Below 768px the label sits on its
  # own line above the pills; from 768px up it shares the line, with every row's
  # pills starting at the same offset.
  FILTER_ROW_CLASSES = %w[
    flex flex-wrap md:flex-nowrap items-baseline gap-y-2 gap-x-3.5 py-2.5
    border-t border-[#f0f0ec] first:border-t-0
  ].freeze

  # Small uppercase muted label. Shared with the by-date year headings, so that
  # the two kinds of section label on the page read the same. Size, weight and
  # color are `!` because the year label is an `h2`, and the `h1`-`h6` rules in
  # app2/global.css sit outside `@layer`, beating unmodified utilities.
  SECTION_LABEL_CLASSES = %w[
    text-[0.8125rem]! font-semibold! tracking-[0.03em] uppercase text-[#8a8a80]!
  ].freeze

  FILTER_LABEL_CLASSES = (SECTION_LABEL_CLASSES + %w[flex-none md:w-38 md:pt-1]).freeze

  # No `list-none` here: bullets are suppressed by `.lifelist-filters ul` in
  # app2/pages/_lifelist.scss, which the utility cannot override.
  FILTER_OPTIONS_CLASSES = %w[
    flex flex-wrap items-baseline gap-1.5 p-0 m-0 md:flex-1 md:min-w-0
  ].freeze

  # One facet: an uppercase label followed by a row of option pills. The pills
  # themselves are styled by `.filter-options` in app2/pages/_lifelist.scss,
  # because `link_to_or_span` renders either an `a` or a `span` and neither
  # carries a class of its own.
  def lifelist_filter_row(label, &)
    tag.li(class: FILTER_ROW_CLASSES) do
      concat tag.span(label, class: FILTER_LABEL_CLASSES)
      concat tag.ul(class: ["filter-options", FILTER_OPTIONS_CLASSES], &)
    end
  end

  # One filter pill: a link, or plain text when it is the option already in
  # effect. This compares the parameter itself rather than using
  # `link_to_or_span`, whose `current_page?` check is unreliable once `sort`
  # lives in the query string — it ignores the current request's query string
  # when the candidate URL has none, and vice versa.
  def lifelist_filter_option(label, param, value, **overrides)
    if params[param].presence == value.presence&.to_s
      tag.span(label)
    else
      link_to(label, amended_params(param => value, **overrides))
    end
  end

  # Fragment cache for a lifelist page or its list fragment. A month combined
  # with any other filter multiplies into too many pages to cache.
  def lifelist_cache(**key, &)
    do_not_cache = params[:month] &&
      (params[:locus] || params[:sort] || params[:year] || params[:day] || boolean_filters.any?)
    cache_unless(do_not_cache,
      amended_params(admin: current_user.admin?, key: Quails::CacheKey.lifelist, locale: I18n.locale, **key), &)
  end

  # " – Motorless – Seen" for whichever boolean filters are in effect, so that
  # filtered pages do not all share one title. Empty when none are.
  def lifelist_filter_title_suffix
    boolean_filters.keys.map { |name| " – #{t("lifelist.list.filter.#{name}")}" }.join
  end

  # A column header sort pill with an arrow inside: a double arrow while the
  # column is available to sort by, a down caret on the current sort.
  # `data-sort-value` lets `lifelist-sort.js` take over the click and sort in
  # place, or with `expand` (a full view column on the basic list) expand it.
  def lifelist_sort_link(label, value, expand: false)
    current = params[:sort].presence == value.presence&.to_s
    content = safe_join([
      tag.span(label, class: "sort-label"),
      tag.span(class: ["sort-icon", "fas", current ? "fa-caret-down" : "fa-sort"], "aria-hidden": true),
    ])
    url_params = expand ? { sort: value, full: "true" } : { sort: value }
    link_to(content, amended_params(url_params),
      class: ["sort-link", ("sort-current" if current)],
      "aria-current": (true if current),
      data: { sort_value: value.to_s, lifelist_expand: (true if expand) })
  end

  # Sort and section keys for `lifelist-sort.js`. Date keys sort as strings in
  # the server's date order: date, then start time (missing last), then id.
  # Last seen and count keys only exist on a Lifelist::FullLifer.
  def lifelist_row_data(lifer, winter)
    first = lifelist_encounter(lifer, :first)
    data = {
      first: lifelist_date_key(first),
      taxon: lifer.species.index_num,
      first_section: "first:#{lifelist_section_year(first, winter)}",
      taxonomy_section: "taxonomy:#{lifer.species.order}|#{lifer.species.family}",
    }
    return data unless lifer.is_a?(Lifelist::FullLifer)

    data.merge(
      last: lifelist_date_key(lifer.last_seen),
      count: lifer.obs_count,
      last_section: "last:#{lifelist_section_year(lifer.last_seen, winter)}"
    )
  end

  # The first or last encounter of a list entry: a Lifelist::FullLifer carries
  # both, while a basic list entry is itself the first encounter.
  def lifelist_encounter(lifer, encounter)
    lifer.is_a?(Lifelist::FullLifer) ? lifer.public_send(:"#{encounter}_seen") : lifer
  end

  def lifelist_date_key(observation)
    time = observation.card.start_time&.rjust(5, "0") || "--:--"
    "#{observation.observ_date.iso8601} #{time} #{observation.id.to_s.rjust(12, "0")}"
  end

  # The year (or winter season) a by-date section groups an encounter under.
  def lifelist_section_year(observation, winter)
    date = observation.observ_date
    winter ? winter_season_of(date) : date.year
  end

  # A boolean filter pill. Unlike the facet options it is always a link, since
  # an active filter links back to its own removal. No `aria-pressed`: this
  # navigates rather than toggling in place, so the role it implies would be
  # wrong; the "on" state is carried by the visible label instead.
  #
  # The checkbox marker is an inline SVG rather than a text glyph, so that it
  # keeps its shape in both states without the width shift a glyph swap causes,
  # and stays invisible to screen readers (which get the "(remove filter)" text
  # instead) and to text browsers.
  def lifelist_toggle_option(name)
    active = boolean_filters[name]
    label = t("lifelist.list.filter.#{name}")
    classes = ["filter-toggle", ("toggle-on" if active)]

    link_to(amended_params(name => active ? nil : "true"), class: classes) do
      safe_join([
        lifelist_toggle_marker(active),
        label,
        (tag.span(t("lifelist.list.filter.remove"), class: "sr-only") if active),
      ].compact)
    end
  end

  # Rounded square, with a checkmark when the filter is on. `currentColor` lets
  # it follow the pill's own text colour in either state.
  def lifelist_toggle_marker(active)
    tag.svg(class: "toggle-marker", viewBox: "0 0 16 16", fill: "none",
      "aria-hidden": true, focusable: false) do
      concat tag.rect(x: 1.5, y: 1.5, width: 13, height: 13, rx: 3.5,
        stroke: "currentColor", "stroke-width": 1.5)
      if active
        concat tag.path(d: "M4.75 8.25 7 10.5l4.25-4.5", stroke: "currentColor",
          "stroke-width": 2, "stroke-linecap": "round", "stroke-linejoin": "round")
      end
    end
  end

  # A winter season is named after the December it starts in: "2021–22".
  def winter_season_label(year)
    "#{year}–#{format("%02d", (year.to_i + 1) % 100)}"
  end

  # The calendar year of a date's winter season (January and February belong to
  # the season that started the previous December).
  def winter_season_of(date)
    date.month <= 2 ? date.year - 1 : date.year
  end

  # CVD-safe categorical palette, kept distinct from the green link color.
  # Dark enough to carry the country name as text on the beige pill background.
  COUNTRY_TEXT_COLORS = {
    "ukraine" => "#00706b",
    "united_kingdom" => "#1a5fb4",
    "poland" => "#4a3aa7",
    "germany" => "#b8460f",
    "netherlands" => "#8a5a00",
    "usa" => "#c22f2f",
    "canada" => "#a83b68",
  }.freeze

  def country_text_color(slug)
    COUNTRY_TEXT_COLORS[slug] ||
      COUNTRY_TEXT_COLORS.values[slug.sum % COUNTRY_TEXT_COLORS.size]
  end

  # "Winnipeg, Adam Lake — Manitoba; Gainsborough Creek — Saskatchewan — Canada"
  def record_day_place(record)
    record.grouped_locations.map do |country, region_groups|
      regions = region_groups.map do |region, locations|
        [locations.map(&:name).join(", "), region&.name].compact.join(" — ")
      end.join("; ")
      [regions, country&.name].compact.join(" — ")
    end.join("; ")
  end

  def ebird_lifelist
    Lifelist::EBird.new
  end

  # Used in charts, to visually represent 0 species as a 1px bar, as opposed to nothing
  def percent_or_pixel(number)
    number.to_f.zero? ? "1px" : "#{number}%"
  end
end
