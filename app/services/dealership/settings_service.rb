class Dealership::SettingsService
  include HTTParty

  def initialize(account)
    @account = account
    @base_url = GlobalConfig.get('DEALERSHIP_API_BASE_URL')['DEALERSHIP_API_BASE_URL']
    @api_key = GlobalConfig.get('DEALERSHIP_API_KEY')['DEALERSHIP_API_KEY']
  end

  def perform(changes)
    return unless @base_url.present? && @api_key.present? && @account.dealership_id.present?

    response = self.class.put(
      "#{@base_url}/api/v1/dealerships/#{@account.dealership_id}",
      body: changes.to_json,
      headers: { 'Content-Type' => 'application/json', 'Authorization' => "Bearer #{@api_key}" }
    )
    Rails.logger.error "Dealership settings update failed: #{response.code} #{response.body}" unless response.success?
  rescue StandardError => e
    Rails.logger.error "Dealership settings update exception: #{e.message}"
  end
end
