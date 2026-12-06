# frozen_string_literal: true

require "flickr/client"

module FlickrConcern
  def self.included(klass)
    klass.helper_method :_FlickrClient, :flickr_admin
  end

  private

  def _FlickrClient # rubocop:disable Naming/MethodName
    @flickr_client ||= Flickr::Client.new
  end

  def flickr_admin
    @flickr_admin ||= ExternalAccount.for(:flickr)
  end
end
