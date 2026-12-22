class Platform::Api::V1::Dealership::AccountsController < PlatformController
  skip_before_action :validate_platform_app_permissible
  before_action :set_resource
  before_action :validate_status, only: :update

  # PATCH /platform/api/v1/dealership/:dealership_id/account
  def update
    return if @resource.update(account_params)

    render json: { error: "Account status update failed: #{@resource.errors.full_messages.to_sentence}" }, status: :unprocessable_entity
  end

  private

  def set_resource
    @resource = Account.find_by(dealership_id: params[:dealership_id])
    render json: { error: 'Account not found' }, status: :not_found if @resource.blank?
  end

  def account_params
    params.permit(:status)
  end

  def validate_status
    return if Account.statuses.key?(account_params[:status])

    render json: { error: "status must be one of: #{Account.statuses.keys.join(', ')}" }, status: :unprocessable_entity
  end
end
