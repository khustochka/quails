# frozen_string_literal: true

class FlickrController < ApplicationController
  administrative

  include FlickrConcern

  before_action except: :auth do
    redirect_to action: :auth if flickr_admin[:access_token].blank?
  end

  def index
  end

  # GET /flickr/auth
  # Always starts a new OAuth authorization; Flickr redirects back here with a verifier,
  # and the obtained token is saved to the Flickr external account.
  def auth
    return render_error("No Flickr API key or secret defined!") if _FlickrClient.error?

    client = _FlickrClient.get
    request_token = session[:flickr_auth_token]
    if params[:oauth_verifier] && request_token && params[:oauth_token] == request_token["oauth_token"]
      session.delete(:flickr_auth_token)
      access = client.get_access_token(request_token["oauth_token"], request_token["oauth_token_secret"], params[:oauth_verifier])
      ExternalAccount.for(:flickr).update_credentials(
        user_id: access["user_nsid"], access_token: access["oauth_token"], access_secret: access["oauth_token_secret"]
      )
      redirect_to external_accounts_path, notice: "Flickr account authenticated"
    else
      request_token = client.get_request_token(oauth_callback: flickr_auth_url)
      session[:flickr_auth_token] = request_token.slice("oauth_token", "oauth_token_secret")
      redirect_to client.get_authorize_url(request_token["oauth_token"], perms: "delete"), allow_other_host: true
    end
  end

  rescue_from FlickRaw::Error do |e|
    render_error(e.message)
  end

  private

  def render_error(message)
    render html: helpers.safe_join([helpers.tag.h2("Error"), message], "\n"), layout: true
  end
end
