class Api::V1::Accounts::ExtensionStatsController < Api::V1::Accounts::BaseController
  before_action :ensure_extension_account
  before_action :validate_params
  before_action :set_stats_user_id
  rescue_from Dealership::StatsService::ApiError, SocketError, SystemCallError, Net::OpenTimeout, Net::ReadTimeout, with: :render_api_error

  def show
    stats = Dealership::StatsService.new(Current.account).fetch(
      from_date: params[:from_date], to_date: params[:to_date], period: params[:period], user_id: @stats_user_id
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

  # Administrators can see the account or any user, everyone else only sees their own stats
  def set_stats_user_id
    return @stats_user_id = params[:user_id] if Current.account_user.administrator?

    @stats_user_id = Current.account_user.extension_user_id
    head :forbidden if @stats_user_id.blank?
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
