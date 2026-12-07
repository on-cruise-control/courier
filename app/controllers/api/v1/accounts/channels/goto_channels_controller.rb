class Api::V1::Accounts::Channels::GotoChannelsController < Api::V1::Accounts::BaseController
  before_action :authorize_request
  before_action :set_channel, only: [:lines, :lookup, :update]

  def authorization
    return render json: { error: 'GoTo is not configured' }, status: :unprocessable_entity if GlobalConfigService.load('GOTO_CLIENT_ID', nil).blank?

    render_authorization_url(Current.account.goto_sms.where.missing(:inbox).first_or_create!)
  end

  def reauthorization
    render_authorization_url(Current.account.goto_sms.find(params[:id]))
  end

  def lines
    lines = Goto::LinesService.new(channel: @channel).perform
    render json: { lines: lines.map { |line| line.slice(:number, :name, :account_key, :account_name) } }
  rescue StandardError => e
    render_goto_error(e)
  end

  # Checks a typed number while the user is still on the form.
  def lookup
    line, error = checked_number
    return render json: { error: error }, status: :unprocessable_entity if error

    render json: line.slice(:number)
  rescue StandardError => e
    render_goto_error(e)
  end

  def update
    return render json: { error: 'phone_number_taken' }, status: :unprocessable_entity if number_taken?
    return render json: { error: 'name_taken' }, status: :unprocessable_entity if name_taken?

    line, error = checked_number
    return render json: { error: error }, status: :unprocessable_entity if error

    ActiveRecord::Base.transaction do
      @channel.update!(phone_number: line[:number], account_key: line[:account_key])
      inbox = Current.account.inboxes.create!(name: params[:name], channel: @channel)
      Goto::WebhookSetupService.new(channel: @channel).perform
      render json: { id: inbox.id }
    end
  rescue StandardError => e
    render_goto_error(e)
  end

  private

  def render_authorization_url(channel)
    state = Goto::CallbacksController.verifier.generate(['channel', channel.id], expires_in: 1.hour)
    render json: { url: channel.authorization_url(state, Goto::CallbacksController.redirect_uri) }
  end

  def name_taken?
    Current.account.inboxes.exists?(['lower(name) = ?', params[:name].to_s.strip.downcase])
  end

  # GoTo only matches E.164 numbers, so "(631) 314-6304" becomes "+16313146304".
  def phone_number
    digits = params[:phone_number].to_s.gsub(/\D/, '')
    "+#{digits.size == 10 ? "1#{digits}" : digits}"
  end

  # The number must be a valid E.164 number that exists in the chosen GoTo account (any of the user's accounts when typed),
  # is active, can text, and the user may text from it.
  def checked_number
    return [nil, 'invalid_number'] unless phone_number.match?(/\A\+\d{10,15}\z/)

    line = Goto::LinesService.new(channel: @channel).find(phone_number, params[:account_key])
    return [nil, 'number_not_found'] unless line
    return [nil, 'sms_not_enabled'] unless line[:sms_enabled] && line[:status] == 'ACTIVE'
    return [nil, 'no_texting_permission'] unless line[:can_text]

    [line, nil]
  end

  def number_taken?
    Channel::GotoSms.where.not(id: @channel.id).exists?(phone_number: phone_number)
  end

  def render_goto_error(error)
    Rails.logger.error "[GOTO] #{error.message}"
    render_could_not_create_error(error.message)
  end

  def authorize_request
    authorize ::Inbox, :create?
  end

  # Channels without an inbox are authorized connections still waiting for a number to be picked.
  def set_channel
    @channel = Current.account.goto_sms.where.missing(:inbox).find(params[:id])
  end
end
