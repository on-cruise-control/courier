class Goto::LinesService
  REQUEST_TIMEOUT = 40
  MAX_ATTEMPTS = 3
  TOTAL_TIMEOUT = 150

  # A failure that can pass on its own (429 or 5xx); any other error status fails right away.
  class RetryableError < StandardError; end

  pattr_initialize [:channel!]

  # The numbers the connected user can use as caller ID in every GoTo account they belong to, following page markers.
  # Status and texting are only checked for the number the user finally picks (see #find).
  def perform
    lines = accounts.flat_map do |account|
      pages('/voice-admin/v1/phone-numbers', accountKey: account[:key], callerIdSelectableByUserKey: user_key, pageSize: 100)
        .map { |item| { number: item['number'], name: item['name'], account_key: account[:key], account_name: account[:name] } }
    end
    lines.uniq { |line| line[:number] }
  end

  # Looks up one E.164 number in the given GoTo account (or in every account of the user when none is given),
  # with the details needed to check it can text (nil when not found).
  def find(number, account_key = nil)
    keys = account_key.present? ? accounts.pluck(:key) & [account_key] : accounts.pluck(:key)
    keys.each do |key|
      item = get!("/voice-admin/v1/phone-numbers?#{{ accountKey: key, number: number }.to_query}")['items'].first
      return phone_details(item, key) if item
    end
    nil
  end

  private

  # Follows nextPageMarker until the last page.
  def pages(path, params = {})
    items = []
    marker = nil
    loop do
      query = params.merge(pageMarker: marker).compact.to_query
      page = get!(query.empty? ? path : "#{path}?#{query}")
      items += page['items']
      marker = page['nextPageMarker']
      return items if marker.blank?
    end
  end

  def phone_details(item, account_key)
    phone = get!("/voice-admin/v1/phone-numbers/#{item['id']}")
    { number: phone['number'], name: phone['name'], account_key: account_key, sms_enabled: phone['smsEnabled'], status: phone['status'],
      can_text: can_text?(item['id']) }
  end

  # Whether the connected user has the TEXTING permission on this number.
  def can_text?(id)
    pages("/voice-admin/v1/phone-numbers/#{id}/permissions").any? do |entry|
      entry['userKey'] == user_key && entry['permissions'].to_a.include?('TEXTING')
    end
  end

  # "Get my GoTo Connect setup" lists one entry per GoTo account the user belongs to.
  def accounts
    @accounts ||= pages('/users/v1/me').pluck('accountKey').uniq.map { |key| { key: key, name: account_name(key) } }
  end

  def account_name(account_key)
    users = get!("/users/v1/users?#{{ accountKey: account_key }.to_query}")['items']
    users.flat_map { |user| user['lines'].to_a }.filter_map { |line| line.dig('organization', 'name') }.first || account_key
  end

  # The user key is the subject of the access token.
  def user_key
    JWT.decode(token, nil, false).first['sub']
  end

  def token
    @token ||= channel.access_token!
  end

  # A timeout, connection error, 429 or 5xx is retried before giving up, while there is time left.
  def get!(path)
    attempts = 0
    begin
      attempts += 1
      request(path)
    rescue Faraday::Error, RetryableError
      raise if attempts >= MAX_ATTEMPTS || time_left <= attempts

      sleep(attempts)
      retry
    end
  end

  def time_left
    @deadline ||= TOTAL_TIMEOUT.seconds.from_now
    @deadline - Time.current
  end

  def request(path)
    raise "GoTo did not answer within #{TOTAL_TIMEOUT}s" unless time_left.positive?

    timeout = [REQUEST_TIMEOUT, time_left].min
    response = Faraday.get("#{Channel::GotoSms::API_URL}#{path}", nil, 'Authorization' => "Bearer #{token}", 'Accept' => 'application/json') do |req|
      req.options.timeout = timeout
      req.options.open_timeout = timeout
    end
    return JSON.parse(response.body) if response.success?

    error = response.status == 429 || response.status >= 500 ? RetryableError : StandardError
    raise error, "GoTo GET #{path} failed (#{response.status}): #{response.body}"
  end
end
