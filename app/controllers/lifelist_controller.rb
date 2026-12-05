# frozen_string_literal: true

class LifelistController < ApplicationController
  BOOLEAN_FILTERS = [:motorless, :exclude_heard_only].freeze

  # "true" is canonical; "1" stays accepted for older links. `Observation.refine`
  # tests these options for truthiness, so a raw value must never reach it — the
  # string "false" would read as on.
  BOOLEAN_FILTER_ON = ["true", "1"].freeze

  # Sorts by a column that only the full view (`full=true`) shows; they turn it
  # on by themselves.
  FULL_SORTS = ["last", "count"].freeze

  # Sent by `lifelist-sort.js` to get only the list, for expanding the full
  # view in place.
  FRAGMENT_HEADER = "X-Lifelist-Fragment"

  layout "application2", only: [:overview, :stats, :show, :winter]

  administrative only: [:chart]

  before_action :normalize_boolean_filters
  before_action :normalize_full, only: [:show, :winter]

  # Responses differ by the fragment header, so caches must not mix them up.
  after_action -> { response.headers["Vary"] = [response.headers["Vary"], FRAGMENT_HEADER].compact.join(", ") },
    only: [:show, :winter]

  localized

  helper_method :grouped_by_country, :grouped_by_year_and_country, :total_species_count,
    :record_species_day, :record_lifers_day, :boolean_filters, :full_lifelist?

  def overview
    @list_life = Lifelist::FirstSeen.full
    @list_current_year = Lifelist::FirstSeen.over(year: Settings.current_year)

    @list_prev_year = Lifelist::FirstSeen.over(year: Settings.current_year - 1)

    @list_canada = Lifelist::FirstSeen.over(locus: "canada")
    @list_ukraine = Lifelist::FirstSeen.over(locus: "ukraine")
    @list_usa = Lifelist::FirstSeen.over(locus: "usa")
    @list_uk = Lifelist::FirstSeen.over(locus: "united_kingdom")
    @list_pl = Lifelist::FirstSeen.over(locus: "poland")

    [@list_life, @list_current_year, @list_prev_year,
      @list_canada, @list_ukraine, @list_usa, @list_uk, @list_pl,].each do |list|
      list.observation_scope = current_user.available_obs
    end
  end

  def show
    allow_params(:year, :month, :day, :locus, :sort, :full, *BOOLEAN_FILTERS)

    raise ActionController::RoutingError, "Illegal argument month=#{params[:month]}" unless
      params[:month].nil? || params[:month].to_s =~ /\A(0?[1-9]|1[0-2])\z/
    raise ActionController::RoutingError, "Illegal argument day=#{params[:day]}" unless
      params[:day].nil? || params[:day].to_s =~ /\A(0?[1-9]|[12][0-9]|3[01])\z/

    build_lifelist(params.permit(:year, :month, :day, :locus))

    # The base lifelist and a country page (real or hardcoded) are valid even
    # when empty (e.g. an empty database). Only a narrowed view that ends up
    # empty is a soft 404.
    narrowed = params[:year] || params[:month] || boolean_filters.any?
    render_lifelist(narrowed && !@lifelist.has_species? ? :not_found : :ok)
  end

  def winter
    allow_params(:year, :locus, :sort, :full, *BOOLEAN_FILTERS)

    build_lifelist(params.permit(:year, :locus).merge(winter: true))

    render_lifelist(@lifelist.has_species? ? :ok : :not_found)
  end

  def ebird
    allow_params(:year, :locus, :sort)
    @lifelist = Lifelist::EBird.new(sort: params[:sort])
  end

  def stats
    @year_data = identified_observations.group("EXTRACT(year FROM observ_date)::integer")
      .order(Arel.sql("EXTRACT(year FROM observ_date)::integer"))

    first_dates = identified_observations.group(:species_id).select("MIN(observ_date) AS first_seen")
    @first_sp_by_year = Observation.from(first_dates, :first_dates)
      .group("EXTRACT(year FROM first_seen)::integer")

    @countries = Country.all
  end

  def chart
    @page_title = "Test the summary / progress charts"
    year = params[:year]&.slice(/\d{4}/)&.to_i || Settings.current_year
    @cell0 = YearSummaryCell.new(year: year - 1)
    @cell = YearProgressCell.new(year: year, offset: 8.hours)
  end

  private

  # Rewrites each filter to "true" or drops it, so that everything downstream —
  # `significant_params` and the links built from it, the page title, the filter
  # bar — sees one canonical value and never an unparsed one. An unrecognised
  # value is dropped rather than rejected: these are shareable URLs, where a
  # stray value should degrade to the unfiltered page.
  def normalize_boolean_filters
    BOOLEAN_FILTERS.each do |name|
      if BOOLEAN_FILTER_ON.include?(params[name])
        params[name] = "true"
      else
        params.delete(name)
      end
    end
  end

  def boolean_filters
    BOOLEAN_FILTERS.select { |name| params[name] }.index_with(true)
  end

  # Canonicalizes `full` the way the boolean filters are, and sets it for the
  # sorts that need it, so that every link built from `significant_params`
  # keeps the full view.
  def normalize_full
    if BOOLEAN_FILTER_ON.include?(params[:full]) || FULL_SORTS.include?(params[:sort])
      params[:full] = "true"
    else
      params.delete(:full)
    end
  end

  # Adds each species' last encounter and encounter count to the first.
  def full_lifelist?
    params[:full].present?
  end

  def lifelist_sorting
    case params[:sort]
    when nil, *FULL_SORTS
      params[:sort]
    when "taxonomy"
      "class"
    else
      raise ActionController::RoutingError, "Illegal argument sort=#{params[:sort]}"
    end
  end

  # The whole page, or only the list when expanding the full view in place.
  def render_lifelist(status)
    if request.headers[FRAGMENT_HEADER]
      render :fragment, layout: false, status: status
    else
      render status: status
    end
  end

  # Shared by the lifelist pages that render the app2 filter bar: the lifelist
  # and its winter variant.
  def build_lifelist(filter)
    # An out-of-range year reaches Date.new via Observation.refine's winter
    # branch and would raise there, so reject it up front.
    raise ActionController::RoutingError, "Illegal argument year=#{params[:year]}" unless
      params[:year].nil? || params[:year].to_s =~ /\A\d{4}\z/

    # Countries are the default region filter; the rest of the publicly indexed
    # loci sit behind a disclosure in the filter bar.
    @countries, @regions = Locus.locs_for_lifelist.partition { |loc| loc.loc_type == "country" }

    klass = full_lifelist? ? Lifelist::Advanced : Lifelist::FirstSeen
    @lifelist = klass.over(filter.merge(boolean_filters)).sort(lifelist_sorting)

    # A locus param resolves to nil only when it is neither a real locus nor a
    # hardcoded country (PlaceholderCountry); such an unknown slug is a 404.
    raise ActiveRecord::RecordNotFound if params[:locus] && @lifelist.locus.nil?

    # A PlaceholderCountry has no row to check, and hardcoded countries are
    # always public.
    raise ActiveRecord::RecordNotFound if @lifelist.locus.is_a?(Locus) &&
      !current_user.available_loci.exists?(id: @lifelist.locus.id)

    @lifelist.observation_scope = current_user.available_obs
    @lifelist.posts_scope = current_user.available_posts
  end

  def identified_observations
    current_user.available_obs.identified.joins(:card)
  end

  def total_species_count
    identified_observations.count_distinct_species
  end

  # Like country_case_sql, these should only execute inside the stats view's
  # fragment cache block, not on every request.
  def record_species_day
    @record_species_day ||= Lifelist::RecordDay.most_species(identified_observations)
  end

  def record_lifers_day
    @record_lifers_day ||= Lifelist::RecordDay.most_lifers(identified_observations)
  end

  def grouped_by_country
    identified_observations.group(country_case_sql)
  end

  def grouped_by_year_and_country
    identified_observations.group("EXTRACT(year FROM observ_date)::integer", country_case_sql)
  end

  # Runs a subtree query per country, so it must stay out of the `stats`
  # action itself — it should only execute (via the helpers above) inside
  # the view's fragment cache block, not on every request.
  def country_case_sql
    @country_case_sql ||=
      if @countries.empty?
        # An empty CASE (no WHEN branches) is a syntax error, so with no
        # countries group everything into a single "no country" bucket.
        "CAST(NULL AS integer)"
      else
        country_mapper = @countries.map do |c|
          " WHEN locus_id IN (#{c.subregion_ids.join(", ")}) THEN #{c.id} "
        end.join
        "(CASE #{country_mapper} END)"
      end
  end
end
