class Goto::LinesService
  REQUEST_TIMEOUT = 30
  MAX_ATTEMPTS = 3

  pattr_initialize [:channel!]

  # The numbers the connected user can use as caller ID, following page markers.
  # Status and texting are only checked for the number the user finally picks (see #find).
  def perform
    lines = account_keys.flat_map do |account_key|
      pages('/voice-admin/v1/phone-numbers', accountKey: account_key, callerIdSelectableByUserKey: user_key, pageSize: 100)
        .map { |item| { number: item['number'], name: item['name'], account_key: account_key } }
    end
    lines.uniq { |line| line[:number] }
  end

  # Looks up one E.164 number anywhere in the account, with the details needed to check it can text (nil when not found).
  def find(number)
    account_keys.each do |account_key|
      item = get!("/voice-admin/v1/phone-numbers?#{{ accountKey: account_key, number: number }.to_query}")['items'].first
      return phone_details(item, account_key) if item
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

  # "Get my GoTo Connect setup" is only used for the account keys.
  def account_keys
    @account_keys ||= pages('/users/v1/me').pluck('accountKey').uniq
  end

  # The user key is the subject of the access token.
  def user_key
    JWT.decode(token, nil, false).first['sub']
  end

  def token
    @token ||= channel.access_token!
  end

  # Any failed call (timeout, connection error, 429, 5xx) is retried before giving up.
  def get!(path)
    attempts = 0
    begin
      attempts += 1
      request(path)
    rescue StandardError
      raise if attempts >= MAX_ATTEMPTS

      sleep(attempts)
      retry
    end
  end

  def request(path)
    response = Faraday.get("#{Channel::GotoSms::API_URL}#{path}", nil, 'Authorization' => "Bearer #{token}", 'Accept' => 'application/json') do |req|
      req.options.timeout = REQUEST_TIMEOUT
      req.options.open_timeout = REQUEST_TIMEOUT
    end
    raise "GoTo GET #{path} failed (#{response.status}): #{response.body}" unless response.success?

    JSON.parse(response.body)
  end
end
