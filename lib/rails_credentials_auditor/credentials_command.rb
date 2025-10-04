# frozen_string_literal: true

# This file patches Rails::Command::CredentialsCommand to add auditing
# It needs to be loaded before the credentials command runs

module RailsCredentialsAuditor
  module CredentialsCommandPatch
    def change_credentials_in_system_editor
      # Determine environment
      environment = options[:environment] || Rails.env || 'development'
      
      # Capture old content before editing
      old_content = capture_current_content
      
      # Call the original Rails method to open editor
      result = super
      
      # Capture new content after editing
      new_content = capture_current_content
      
      # Audit the changes
      audit_credential_changes(environment, old_content, new_content)
      
      result
    end
    
    private
    
    def capture_current_content
      begin
        credentials.read || ""
      rescue ActiveSupport::EncryptedFile::MissingContentError, 
             ActiveSupport::MessageEncryptor::InvalidMessage,
             Errno::ENOENT
        ""
      end
    end
    
    def audit_credential_changes(environment, old_content, new_content)
      return if old_content == new_content
      
      begin
        require 'rails_credentials_auditor/auditor'
        auditor = RailsCredentialsAuditor::Auditor.new(environment)
        auditor.audit_changes(old_content, new_content)
        
        # Show success message
        log_file = Rails.root.join('log', "#{environment}.json")
        if File.exist?(log_file)
          say "\n✓ Credentials changes audited and logged to log/#{environment}.json", :green
        end
      rescue => e
        # Don't break credentials command if auditing fails
        say "\nWarning: Credentials auditing failed - #{e.message}", :yellow if ENV['DEBUG']
      end
    end
  end
end

# Apply the patch immediately when this file is loaded
if defined?(Rails::Command::CredentialsCommand)
  Rails::Command::CredentialsCommand.prepend(RailsCredentialsAuditor::CredentialsCommandPatch)
end