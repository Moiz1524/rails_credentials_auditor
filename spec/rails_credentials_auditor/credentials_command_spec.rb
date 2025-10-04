# frozen_string_literal: true

require 'spec_helper'
require 'rails'
require 'active_support/encrypted_file'
require 'tmpdir'
require 'json'

# Mock Rails::Command::CredentialsCommand
module Rails
  module Command
    class CredentialsCommand
      attr_reader :options, :credentials_content
      
      def initialize(options = {})
        @options = options
        @credentials_content = ""
      end
      
      def change_credentials_in_system_editor
        # Simulate editing - this will be overridden by our patch
        @credentials_content = "edited: true"
      end
      
      def credentials
        @credentials ||= MockCredentials.new(@credentials_content)
      end
      
      def say(message, color = nil)
        # Mock say method
      end
    end
    
    class MockCredentials
      def initialize(content)
        @content = content
      end
      
      def read
        @content
      end
    end
  end
end

require 'rails_credentials_auditor/credentials_command'

RSpec.describe RailsCredentialsAuditor::CredentialsCommandPatch do
  let(:test_app_dir) { Dir.mktmpdir('credentials_command_test') }
  let(:log_dir) { File.join(test_app_dir, 'log') }
  
  before do
    FileUtils.mkdir_p(log_dir)
    
    # Mock Rails.root and Rails.env
    allow(Rails).to receive(:root).and_return(Pathname.new(test_app_dir))
    allow(Rails).to receive(:env).and_return('development')
    
    # Mock git config
    allow_any_instance_of(RailsCredentialsAuditor::Auditor).to receive(:`).with('git config user.name').and_return("Test User\n")
    allow_any_instance_of(RailsCredentialsAuditor::Auditor).to receive(:`).with('git config user.email').and_return("test@example.com\n")
    allow(Time).to receive(:now).and_return(Time.parse('2025-10-05T14:30:00Z'))
  end
  
  after do
    FileUtils.rm_rf(test_app_dir)
  end

  describe 'module prepending' do
    it 'prepends to Rails::Command::CredentialsCommand' do
      expect(Rails::Command::CredentialsCommand.ancestors).to include(
        RailsCredentialsAuditor::CredentialsCommandPatch
      )
    end
  end

  describe '#change_credentials_in_system_editor' do
    let(:command) { Rails::Command::CredentialsCommand.new(options) }
    let(:options) { {} }
    
    context 'with default environment' do
      let(:options) { {} }
      
      before do
        # Mock credentials to simulate before/after states
        allow(command.credentials).to receive(:read).and_return("old: value", "new: value")
      end
      
      it 'captures old content before editing' do
        expect(command.credentials).to receive(:read).and_return("old: value").ordered
        command.change_credentials_in_system_editor
      end
      
      it 'captures new content after editing' do
        expect(command.credentials).to receive(:read).twice.and_return("old: value", "new: value")
        command.change_credentials_in_system_editor
      end
      
      it 'audits the changes' do
        allow(command.credentials).to receive(:read).and_return("old: value", "new: value")
        
        expect_any_instance_of(RailsCredentialsAuditor::Auditor).to receive(:audit_changes)
          .with("old: value", "new: value")
        
        command.change_credentials_in_system_editor
      end
      
      it 'creates a log file with changes' do
        allow(command.credentials).to receive(:read).and_return("", "key: value")
        
        command.change_credentials_in_system_editor
        
        log_file = File.join(log_dir, 'development.json')
        expect(File.exist?(log_file)).to be true
        
        entries = JSON.parse(File.read(log_file))
        expect(entries.size).to eq(1)
        expect(entries.first).to include(
          'action' => 'added',
          'key' => 'key',
          'new_value' => 'value'
        )
      end
      
      it 'displays success message when changes are made' do
        allow(command.credentials).to receive(:read).and_return("", "key: value")
        
        expect(command).to receive(:say).with(
          /Credentials changes audited and logged to log\/development\.json/,
          :green
        )
        
        command.change_credentials_in_system_editor
      end
    end
    
    context 'with specific environment' do
      let(:options) { { environment: 'production' } }
      
      it 'uses the specified environment for auditing' do
        allow(command.credentials).to receive(:read).and_return("", "prod: value")
        
        expect(RailsCredentialsAuditor::Auditor).to receive(:new)
          .with('production')
          .and_call_original
        
        command.change_credentials_in_system_editor
      end
      
      it 'creates environment-specific log file' do
        allow(command.credentials).to receive(:read).and_return("", "prod_key: prod_value")
        
        command.change_credentials_in_system_editor
        
        log_file = File.join(log_dir, 'production.json')
        expect(File.exist?(log_file)).to be true
        
        entries = JSON.parse(File.read(log_file))
        expect(entries.first['key']).to eq('prod_key')
      end
    end
    
    context 'when no changes are made' do
      let(:options) { {} }
      
      it 'does not create log entries' do
        allow(command.credentials).to receive(:read).and_return("same: value", "same: value")
        
        command.change_credentials_in_system_editor
        
        log_file = File.join(log_dir, 'development.json')
        expect(File.exist?(log_file)).to be false
      end
      
      it 'does not display success message' do
        allow(command.credentials).to receive(:read).and_return("same: value", "same: value")
        
        expect(command).not_to receive(:say).with(/Credentials changes audited/, :green)
        
        command.change_credentials_in_system_editor
      end
    end
    
    context 'when credentials file does not exist' do
      let(:options) { {} }
      
      it 'handles MissingContentError gracefully' do
        allow(command.credentials).to receive(:read)
          .and_raise(ActiveSupport::EncryptedFile::MissingContentError)
        
        expect { command.change_credentials_in_system_editor }.not_to raise_error
      end
      
      it 'handles InvalidMessage error gracefully' do
        allow(command.credentials).to receive(:read)
          .and_raise(ActiveSupport::MessageEncryptor::InvalidMessage)
        
        expect { command.change_credentials_in_system_editor }.not_to raise_error
      end
      
      it 'handles file not found error gracefully' do
        allow(command.credentials).to receive(:read).and_raise(Errno::ENOENT)
        
        expect { command.change_credentials_in_system_editor }.not_to raise_error
      end
    end
    
    context 'when auditing fails' do
      let(:options) { {} }
      
      it 'does not break the credentials command' do
        allow(command.credentials).to receive(:read).and_return("", "key: value")
        allow_any_instance_of(RailsCredentialsAuditor::Auditor).to receive(:audit_changes)
          .and_raise(StandardError.new("Audit failed"))
        
        expect { command.change_credentials_in_system_editor }.not_to raise_error
      end
      
      it 'displays warning message when DEBUG is enabled' do
        ENV['DEBUG'] = 'true'
        allow(command.credentials).to receive(:read).and_return("", "key: value")
        allow_any_instance_of(RailsCredentialsAuditor::Auditor).to receive(:audit_changes)
          .and_raise(StandardError.new("Audit failed"))
        
        expect(command).to receive(:say).with(/Credentials auditing failed/, :yellow)
        
        command.change_credentials_in_system_editor
        
        ENV.delete('DEBUG')
      end
    end
  end
  
  describe 'private methods' do
    let(:command) { Rails::Command::CredentialsCommand.new({}) }
    
    describe '#capture_current_content' do
      it 'returns credentials content when available' do
        allow(command.credentials).to receive(:read).and_return("test: content")
        
        expect(command.send(:capture_current_content)).to eq("test: content")
      end
      
      it 'returns empty string when content is missing' do
        allow(command.credentials).to receive(:read)
          .and_raise(ActiveSupport::EncryptedFile::MissingContentError)
        
        expect(command.send(:capture_current_content)).to eq("")
      end
      
      it 'returns empty string on InvalidMessage error' do
        allow(command.credentials).to receive(:read)
          .and_raise(ActiveSupport::MessageEncryptor::InvalidMessage)
        
        expect(command.send(:capture_current_content)).to eq("")
      end
      
      it 'returns empty string when file does not exist' do
        allow(command.credentials).to receive(:read).and_raise(Errno::ENOENT)
        
        expect(command.send(:capture_current_content)).to eq("")
      end
    end
    
    describe '#audit_credential_changes' do
      let(:command) { Rails::Command::CredentialsCommand.new({}) }
      
      it 'does nothing when content is unchanged' do
        expect(RailsCredentialsAuditor::Auditor).not_to receive(:new)
        
        command.send(:audit_credential_changes, 'development', 'same', 'same')
      end
      
      it 'creates auditor with correct environment' do
        expect(RailsCredentialsAuditor::Auditor).to receive(:new)
          .with('production')
          .and_call_original
        
        command.send(:audit_credential_changes, 'production', '', 'new: value')
      end
      
      it 'calls audit_changes with old and new content' do
        auditor = instance_double(RailsCredentialsAuditor::Auditor)
        allow(RailsCredentialsAuditor::Auditor).to receive(:new).and_return(auditor)
        
        expect(auditor).to receive(:audit_changes).with('old', 'new')
        
        command.send(:audit_credential_changes, 'development', 'old', 'new')
      end
    end
  end
end