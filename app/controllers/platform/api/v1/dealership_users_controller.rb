class Platform::Api::V1::DealershipUsersController < PlatformController
  before_action :start_timer
  before_action :validate_params, only: :create
  before_action :set_dealership_account, only: [:index, :create]
  before_action :validate_role, only: :create

  def index
    @account_users = @account.account_users.user_type_extension_user.includes(:user).order(:id)
  end

  def create
    @result = Platform::DealershipUserBuilder.new(platform_app: @platform_app, account: @account, **builder_params).perform
    @message = response_message(@result)
  end

  private

  def start_timer
    @started_at = Process.clock_gettime(Process::CLOCK_MONOTONIC)
  end

  def response_message(result)
    ignored = result.ignored_fields
    [base_message(result), ("Cannot update: #{ignored.join(', ')}" if ignored.any?)].compact.join('. ')
  end

  def base_message(result)
    return 'User and account user created' if result.user_created?
    return 'User exists, account user created' if result.account_user_created?
    return "Account user updated: #{result.updated_fields.join(', ')}" if result.updated_fields.any?

    'User and account user already exist'
  end

  def builder_params
    params.permit(:email, :name, :first_name, :password, :extension_user_id, :role).to_h.symbolize_keys
  end

  def validate_params
    missing = required_params.select { |key| params[key].blank? }
    render json: { error: "Missing required params: #{missing.join(', ')}" }, status: :unprocessable_entity if missing.any?
  end

  # The password is only needed to create a new user
  def required_params
    required = [:dealership_id, :email, :extension_user_id]
    required << :password if User.from_email(params[:email]).blank?
    required
  end

  def dealership_account
    accounts = Account.where(dealership_id: params[:dealership_id]).order(:id).to_a
    accounts.find(&:extension_enabled?) || accounts.first
  end

  def set_dealership_account
    return render json: { error: 'Missing required params: dealership_id' }, status: :unprocessable_entity if params[:dealership_id].blank?

    @account = dealership_account
    render json: { error: "Account doesn't exist" }, status: :not_found if @account.blank?
  end

  def validate_role
    return if params[:role].blank? || AccountUser.roles.key?(params[:role])

    render json: { error: 'Invalid role' }, status: :unprocessable_entity
  end
end
