# Fetches Auto Lister posting stats (account-wide, or for one user) from the Pressroom API.
class Dealership::StatsService
  include HTTParty

  class ApiError < StandardError; end

  PERIODS = %w[daily weekly monthly].freeze

  def initialize(account)
    @account = account
    @base_url = GlobalConfig.get('DEALERSHIP_API_BASE_URL')['DEALERSHIP_API_BASE_URL']
    @api_key = GlobalConfig.get('DEALERSHIP_API_KEY')['DEALERSHIP_API_KEY']
  end

  def fetch(from_date:, to_date:, period:, user_id: nil)
    query = { dealership_id: @account.dealership_id, user_id: user_id.presence, from_date: from_date, to_date: to_date, period: period }.compact
    response = self.class.get("#{@base_url}/api/v1/auto-lister/stats", query: query, headers: headers, timeout: 30)
    raise ApiError, "Pressroom stats API failed: #{response.code} #{response.body}" unless response.success?

    data = response.parsed_response.dig('body', 'data') if response.parsed_response.is_a?(Hash)
    raise ApiError, "Pressroom stats API returned no data: #{response.body}" if data.blank?

    data
  end

  private

  def headers
    { 'Content-Type' => 'application/json', 'Accept' => 'application/json', 'Authorization' => "Bearer #{@api_key}" }
  end
end
