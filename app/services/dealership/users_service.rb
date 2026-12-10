# Lists and updates the dealership's Auto Lister (extension) users via the Pressroom API.
class Dealership::UsersService
  include HTTParty

  class ApiError < StandardError; end

  STATUSES = %w[active inactive].freeze
  PAGE_SIZE = 10

  def initialize(account)
    @account = account
    @base_url = GlobalConfig.get('DEALERSHIP_API_BASE_URL')['DEALERSHIP_API_BASE_URL']
    @api_key = GlobalConfig.get('DEALERSHIP_API_KEY')['DEALERSHIP_API_KEY']
  end

  def list(status: nil, search: nil, page: 1, page_size: PAGE_SIZE)
    query = { dealership: @account.dealership_id, status: status.presence, q: search.presence, page: page, page_size: page_size }.compact
    data_from(self.class.get(users_url, query: query, headers: headers, timeout: 30))
  end

  def update_status(user_id, status)
    url = "#{users_url}/#{user_id}/status"
    data_from(self.class.patch(url, body: { status: status }.to_json, headers: headers, timeout: 30))
  end

  private

  def users_url
    "#{@base_url}/api/v1/auto-lister/users"
  end

  def headers
    { 'Content-Type' => 'application/json', 'Accept' => 'application/json', 'Authorization' => "Bearer #{@api_key}" }
  end

  def data_from(response)
    raise ApiError, "Pressroom users API failed: #{response.code} #{response.body}" unless response.success?

    response.parsed_response.dig('body', 'data')
  end
end
