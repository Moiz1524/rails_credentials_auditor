# frozen_string_literal: true

require_relative "rails_credentials_auditor/version"
require_relative "rails_credentials_auditor/diff_tracker"
require_relative "rails_credentials_auditor/auditor"

if defined?(Rails::Railtie)
  require_relative "rails_credentials_auditor/railtie"
end

# Load command patch if Rails::Command is available
if defined?(Rails::Command)
  require_relative "rails_credentials_auditor/credentials_command"
end

module RailsCredentialsAuditor
  class Error < StandardError; end
end