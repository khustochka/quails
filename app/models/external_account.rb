# frozen_string_literal: true

# Credentials for a third-party service, one record per service.
# The service's non-secret field (named per service, e.g. Flickr's +user_id+) is stored in plain +username+;
# secrets are kept together in +credentials+, an encrypted JSON hash.
# Credentials encrypted with other keys (e.g. a production dump loaded locally) read as empty,
# assigning new ones replaces them, and so does saving with update_credentials.
class ExternalAccount < ApplicationRecord
  SERVICES = {
    "flickr" => { name: "Flickr", username: :user_id, secrets: [:access_token, :access_secret] },
    "livejournal" => { name: "LiveJournal", username: :username, secrets: [:password] },
    "birdnik" => { name: "Birdnik", username: :username, secrets: [:password] },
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
    username_field?(field) ? username : credentials[field.to_s]
  end

  def service_name
    config[:name]
  end

  def fields
    [config[:username], *config[:secrets]]
  end

  def secret_field?(field)
    config[:secrets].include?(field.to_s.to_sym)
  end

  def clear_secret(field)
    raise ArgumentError, "#{field} is not a secret of #{service}" unless secret_field?(field)

    update(credentials: credentials.except(field.to_s))
  end

  # Blank secrets are ignored, so that a form that never shows them does not erase them.
  # A blank username is removed.
  def update_credentials(values)
    values = values.to_h.stringify_keys
    self.username = values[config[:username].to_s].presence if values.key?(config[:username].to_s)
    secrets = values.slice(*config[:secrets].map(&:to_s)).compact_blank
    self.credentials = credentials.merge(secrets) if secrets.any? || undecryptable?
    save
  end

  private

  def config
    SERVICES.fetch(service)
  end

  def username_field?(field)
    field.to_s.to_sym == config[:username]
  end
end
