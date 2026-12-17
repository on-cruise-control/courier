class Api::V1::Accounts::ExtensionStatsController < Api::V1::Accounts::BaseController
  before_action :ensure_extension_account
  before_action :ensure_administrator
  before_action :validate_params
  rescue_from Dealership::StatsService::ApiError, SocketError, SystemCallError, Net::OpenTimeout, Net::ReadTimeout, with: :render_api_error

  def show
    stats = Dealership::StatsService.new(Current.account).fetch(
      from_date: params[:from_date], to_date: params[:to_date], period: params[:period], user_id: params[:user_id]
    )
    render json: { payload: stats }
  end

  private

  def extension_account_allowed?
    true
  end

  def ensure_extension_account
    head :forbidden unless Current.account.extension_enabled?
  end

  def ensure_administrator
    raise Pundit::NotAuthorizedError unless Current.account_user.administrator?
  end

  def validate_params
    return if params[:from_date].present? && params[:to_date].present? && Dealership::StatsService::PERIODS.include?(params[:period])

    head :unprocessable_entity
  end

  def render_api_error(error)
    Rails.logger.error(error.message)
    head :bad_gateway
  end
end
