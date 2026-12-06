# frozen_string_literal: true

class ExternalAccountsController < ApplicationController
  administrative

  # GET /settings/accounts
  def index
    @accounts = ExternalAccount::SERVICES.keys.map { |service| ExternalAccount.for(service) }
  end

  # PATCH /settings/accounts/:service
  def update
    account = find_account
    if account.update_credentials(params.fetch(:external_account, {}).permit(*account.fields))
      redirect_to external_accounts_path, notice: "#{account.service_name} account saved"
    else
      redirect_to external_accounts_path, alert: account.errors.full_messages.to_sentence
    end
  end

  # DELETE /settings/accounts/:service/secrets/:field
  def clear_secret
    account = find_account
    field = params[:field]
    raise ActionController::RoutingError, "Unknown secret" unless account.secret_field?(field)

    account.clear_secret(field) if account.persisted?
    redirect_to external_accounts_path, notice: "#{account.service_name} #{field.humanize(capitalize: false)} cleared", status: :see_other
  end

  private

  def find_account
    raise ActionController::RoutingError, "Unknown service" unless ExternalAccount::SERVICES.key?(params[:service])

    ExternalAccount.for(params[:service])
  end
end
