require 'rack-timeout'

# Reduce noise by filtering state=ready and state=completed which are logged at INFO level
Rails.application.config.after_initialize do
  Rack::Timeout::Logger.level = Logger::ERROR
end

# GoTo setup requests page through every number of every GoTo account the user belongs to (each GoTo call may take up to 40s and
# is retried), so they get a longer limit than the default 15s. Every other request keeps the default.
class Rack::Timeout::WithGotoTimeout < Rack::Timeout
  GOTO_PATH = %r{\A/api/v1/accounts/\d+/(channels/goto_channels|goto_configuration)(/|\z)}
  GOTO_SERVICE_TIMEOUT = 180

  def initialize(app, **)
    super
    @goto_timeout = Rack::Timeout.new(app, service_timeout: GOTO_SERVICE_TIMEOUT, service_past_wait: true)
  end

  def call(env)
    env['PATH_INFO'].match?(GOTO_PATH) ? @goto_timeout.call(env) : super
  end
end

Rails.application.config.middleware.swap Rack::Timeout, Rack::Timeout::WithGotoTimeout if Rails.env.production?
