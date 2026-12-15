class Api::V1::Accounts::ExtensionUsersController < Api::V1::Accounts::BaseController
  before_action :ensure_extension_account
  before_action :ensure_administrator, only: [:update]
  before_action :validate_status, only: [:update]
  rescue_from Dealership::UsersService::ApiError, with: :render_api_error

  def index
    data = users_service.list(
      status: params[:status], search: params[:search], page: (params[:page] || 1).to_i, page_size: page_size
    )
    render json: {
      payload: data['results'],
      meta: {
        count: data['count'],
        page_size: page_size,
        dealership_name: data['results'].first&.dig('dealership', 'name')
      }
    }
  end

  def update
    render json: { payload: users_service.update_status(params[:id], params[:status]) }
  end

  private

  def extension_account_allowed?
    true
  end

  def page_size
    (params[:page_size] || Dealership::UsersService::PAGE_SIZE).to_i
  end

  def users_service
    Dealership::UsersService.new(Current.account)
  end

  def ensure_extension_account
    head :forbidden unless Current.account.extension_enabled?
  end

  # Agents can view extension users; only administrators can change their status
  def ensure_administrator
    raise Pundit::NotAuthorizedError unless Current.account_user.administrator?
  end

  def validate_status
    head :unprocessable_entity unless Dealership::UsersService::STATUSES.include?(params[:status])
  end

  def render_api_error(error)
    Rails.logger.error(error.message)
    render json: { error: error.message }, status: :bad_gateway
  end
end
