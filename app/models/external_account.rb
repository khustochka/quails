# frozen_string_literal: true

# Credentials for a third-party service, one record per service.
# All fields of a service are kept together in +credentials+, an encrypted JSON hash.
# Credentials encrypted with other keys (e.g. a production dump loaded locally) read as empty,
# and assigning new ones replaces them.
class ExternalAccount < ApplicationRecord
  SERVICES = {
    "flickr" => { name: "Flickr", fields: { user_id: :plain, access_token: :secret, access_secret: :secret } },
    "livejournal" => { name: "LiveJournal", fields: { username: :plain, password: :secret } },
    "birdnik" => { name: "Birdnik", fields: { username: :plain, password: :secret } },
  }.freeze

  validates :service, inclusion: { in: SERVICES.keys }, uniqueness: true

  serialize :credentials, coder: JSON, type: Hash
  encrypts :credentials

  def self.for(service)
    find_or_initialize_by(service: service.to_s)
  end

  def credentials
    super
  rescue ActiveRecord::Encryption::Errors::Decryption
    @undecryptable = true
    {}
  end

  def credentials=(value)
    # Dirty tracking would decrypt the stored value to compare against it.
    if undecryptable?
      @attributes.write_from_database("credentials", nil)
      @undecryptable = false
    end
    super
  end

  def undecryptable?
    credentials
    @undecryptable.present?
  end

  def [](field)
    credentials[field.to_s]
  end

  def service_name
    SERVICES.fetch(service)[:name]
  end

  def fields
    SERVICES.fetch(service)[:fields].keys
  end

  def secret_field?(field)
    SERVICES.fetch(service)[:fields][field.to_s.to_sym] == :secret
  end

  def clear_secret(field)
    raise ArgumentError, "#{field} is not a secret of #{service}" unless secret_field?(field)

    update(credentials: credentials.except(field.to_s))
  end

  # Blank secrets are ignored, so that a form that never shows them does not erase them.
  # Blank plain fields are removed.
  def update_credentials(values)
    values = values.to_h.stringify_keys.slice(*fields.map(&:to_s))
    values.reject! { |field, value| secret_field?(field) && value.blank? }
    update(credentials: credentials.merge(values).compact_blank)
  end
end
