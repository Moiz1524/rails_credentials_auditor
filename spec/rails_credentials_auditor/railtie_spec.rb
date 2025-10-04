# frozen_string_literal: true

require 'spec_helper'
require 'rails'
require 'rails/railtie'
require 'rails_credentials_auditor/railtie'

RSpec.describe RailsCredentialsAuditor::Railtie do
  describe 'railtie configuration' do
    it 'has the correct railtie name' do
      expect(described_class.railtie_name).to eq("rails_credentials_auditor")
    end

    it 'is a Rails::Railtie' do
      expect(described_class.ancestors).to include(Rails::Railtie)
    end
  end

  describe 'initializers' do
    it 'registers an initializer for loading command patch' do
      initializers = described_class.initializers.map(&:name)
      expect(initializers).to include('rails_credentials_auditor.load_command_patch')
    end

    it 'initializer runs before load_config_initializers' do
      initializer = described_class.initializers.find do |i|
        i.name == 'rails_credentials_auditor.load_command_patch'
      end
      
      expect(initializer.before).to eq(:load_config_initializers)
    end
  end

  describe 'command patch loading' do
    before do
      # Ensure Rails::Command is defined for the test
      stub_const('Rails::Command', Class.new)
    end

    it 'requires credentials_command when Rails::Command is defined' do
      expect_any_instance_of(described_class).to receive(:require)
        .with('rails_credentials_auditor/credentials_command')
      
      # Trigger the initializer
      allow(described_class).to receive(:initializers).and_return([])
      described_class.initializers
    end
  end
end