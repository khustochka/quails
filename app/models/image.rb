# frozen_string_literal: true

class Image < Media
  include DecoratedModel

  invalidates Quails::CacheKey.gallery

  STATES = %w(PUBLIC NOINDEX POST_ONLY EBIRD_ONLY PRIVATE)

  # The association chain behind `stored_image.variant(...).url`. Querying Image
  # directly gets this from the default scope's `with_attached_stored_image`, but
  # eager-loading *through* another association does not apply Image's default
  # scope — so nest this under the association instead (e.g.
  # `includes(image: Image::VARIANT_PRELOAD)`). Without it each `.url` call costs
  # three queries: attachment, variant record, variant blob.
  VARIANT_PRELOAD = { stored_image_attachment: { blob: { variant_records: { image_attachment: :blob } } } }.freeze

  has_one_attached :stored_image do |attachable|
    attachable.variant :small, ImageRepresenter.variant_format(:small).merge(preprocessed: true)
    attachable.variant :thumbnail, ImageRepresenter.variant_format(:thumbnail).merge(preprocessed: true)
    attachable.variant :medium, ImageRepresenter.variant_format(:medium)
    attachable.variant :large, ImageRepresenter.variant_format(:large)
  end

  normalizes :external_id, with: ->(v) { v.presence }

  validates :external_id, uniqueness: true, allow_nil: true
  validates :status, inclusion: STATES, presence: true, length: { maximum: 16 }

  validate :has_attached_image
  validate :stored_image_valid_content_type
  validate :blob_uniqueness

  default_scope -> { where(media_type: "photo").with_attached_stored_image }

  scope :unflickred, -> { where(external_id: nil) }

  # Callbacks
  after_create do
    species.each(&:update_image)
  end

  # FIXME: the NEW post is touched if it exists, but not the OLD!
  after_save do
    cards.preload(:post_core).map(&:post_core).uniq.each { |c| c.try(:touch) }
    observations.preload(:post_core).map(&:post_core).uniq.each { |c| c.try(:touch) }
  end

  before_destroy do
    # Save observation ids to make after_destroy work properly
    @cached_observation_ids = observation_ids
  end

  after_destroy do
    base_obs = Observation.where(id: @cached_observation_ids)
    species = Species.where(id: base_obs.select(:species_id).distinct)
    species.each(&:update_image)

    cards = Card.where(id: base_obs.select(:card_id)).preload(:post_core)
    cards.map(&:post_core).uniq.each { |c| c.try(:touch) }

    observations = base_obs.preload(:post_core)
    observations.map(&:post_core).uniq.each { |c| c.try(:touch) }
  end

  # Scopes

  scope :indexable, lambda { where("status <> 'NOINDEX'") }

  scope :basic_order, -> { order(:index_num, "media.created_at", "media.id") }

  # Instance methods

  def flickr_id
    external_id
  end

  def flickr_id=(val)
    self.external_id = val
  end

  def on_flickr?
    flickr_id.present?
  end

  def on_storage?
    stored_image.attachment.present?
  end

  def multi?
    species.size > 1
  end

  # ORDERING_COLUMNS = %w(cards.observ_date cards.locus_id species.index_num media.created_at media.id)
  OBSERVED_ORDER = %w(cards.observ_date cards.locus_id media.created_at media.id)
  PREV_NEXT_ORDER = -"ORDER BY #{OBSERVED_ORDER.join(", ")}"

  def self.observed_order
    joins("INNER JOIN cards ON observations.card_id = cards.id").order(*OBSERVED_ORDER)
  end

  def prev_by_species(sp)
    prev_next_by(sp)[-1]
  end

  def next_by_species(sp)
    prev_next_by(sp)[1]
  end

  # Formatting

  def to_thumbnail
    title = decorated.title
    Thumbnail.new(self, title, self, { image: { id: id } })
  end

  def stored_image_to_asset_item
    ImageAssetItem.new(
      :storage,
      stored_image.metadata[:width],
      stored_image.metadata[:height],
      stored_image_thumbnail_variant.url
    )
  end

  def stored_image_thumbnail_variant
    stored_image.variant(:thumbnail)
  end

  # FIXME: another duplication...
  def thumbnail_variant
    if on_storage?
      stored_image_thumbnail_variant
    elsif on_flickr?
      assets_cache.externals.thumbnail.full_url
    else
      assets_cache.locals.thumbnail.full_url
    end
  end

  def representer
    @representer ||= ImageRepresenter.new(self)
  end

  private

  def prev_next_by(sp)
    @prev_next ||= {}
    if @prev_next[sp]
      return @prev_next[sp]
    end

    # Calculate row number for every image under partition.
    # observations.species_id is denormalized, so we partition/filter on it
    # directly without joining taxa and species.
    window =
      Image.select("media.*, row_number() over (partition by observations.species_id #{PREV_NEXT_ORDER}) as rn")
        .joins(
          <<~SQL.squish
            INNER JOIN "media_observations" ON "media_observations"."media_id" = "media"."id"
            INNER JOIN "observations" ON "observations"."id" = "media_observations"."observation_id"
            INNER JOIN "cards" ON "cards"."id" = "observations"."card_id"
          SQL
        )
        .where(observations: { species_id: sp.id })
    # Join ranked tables by neighbouring images
    # Select neighbours of the sought one, exclude duplication
    quoted_id = self.class.connection.quote(id)
    q = "with ranked as (#{window.to_sql})
      select that.*, that.rn - this.rn as diff
      from ranked that
      join ranked this on that.rn between this.rn-1 and this.rn+1
      where this.id=#{quoted_id} and this.rn <> that.rn"
    @prev_next[sp] = Image.find_by_sql(q).index_by(&:diff)
  end

  def has_attached_image
    has_image = flickr_id || assets_cache.any? || stored_image.attachment
    if !has_image
      errors.add(:base, "should have an image attached")
    end
  end

  def stored_image_valid_content_type
    # Convoluted because not all associations are created for unsaved image
    if stored_image.attachment&.blob && !stored_image&.blob&.image?
      errors.add(:stored_image, "should have an image content type")
    end
  end

  def blob_uniqueness
    blob = stored_image.attachment&.blob
    if blob
      if Image.joins(:stored_image_attachment).where(active_storage_attachments: { blob_id: blob.id }).where.not(id: id).exists?
        errors.add(:stored_image, "blob already in use by another image")
      end
    end
  end
end
