# frozen_string_literal: true

require 'rails/railtie'

module RailsCredentialsAuditor
  class Railtie < Rails::Railtie
    railtie_name :rails_credentials_auditor

    # This ensures our command patch is loaded when Rails boots
    initializer "rails_credentials_auditor.load_command_patch", before: :load_config_initializers do
      if defined?(Rails::Command)
        require 'rails_credentials_auditor/credentials_command'
      end
    end
  end
end