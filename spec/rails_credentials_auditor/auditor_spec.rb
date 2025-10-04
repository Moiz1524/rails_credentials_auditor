# frozen_string_literal: true

require 'spec_helper'
require 'rails_credentials_auditor/auditor'
require 'tmpdir'
require 'json'

RSpec.describe RailsCredentialsAuditor::Auditor do
  let(:test_log_dir) { Dir.mktmpdir('rca_test_log') }
  let(:environment) { 'test' }
  let(:auditor) { described_class.new(environment, test_log_dir) }

  after do
    FileUtils.rm_rf(test_log_dir) if Dir.exist?(test_log_dir)
  end

  describe '#initialize' do
    it 'sets environment and log directory' do
      expect(auditor.environment).to eq('test')
      expect(auditor.log_dir.to_s).to eq(test_log_dir)
    end

    it 'creates log directory if it does not exist' do
      new_log_dir = File.join(test_log_dir, 'nested', 'logs')
      described_class.new(environment, new_log_dir)
      expect(Dir.exist?(new_log_dir)).to be true
    end
  end

  describe '#audit_changes' do
    let(:old_content) do
      <<~YAML
        database:
          password: old_secret
      YAML
    end

    let(:new_content) do
      <<~YAML
        database:
          password: new_secret
        api_key: added_key
      YAML
    end

    before do
      allow(auditor).to receive(:`).with('git config user.name').and_return("John Doe\n")
      allow(auditor).to receive(:`).with('git config user.email').and_return("john@example.com\n")
      allow(Time).to receive(:now).and_return(Time.new('2025-01-15T10:30:00Z'))
    end

    it 'creates log entries for changes' do
      auditor.audit_changes(old_content, new_content)
      
      log_file = File.join(test_log_dir, 'test.json')
      expect(File.exist?(log_file)).to be true
      
      entries = JSON.parse(File.read(log_file))
      expect(entries.size).to eq(2)
      
      # Check the modified entry
      modified_entry = entries.find { |e| e['action'] == 'modified' }
      expect(modified_entry).to include(
        'timestamp' => '2025-01-15T10:30:00Z',
        'user_name' => 'John Doe',
        'user_email' => 'john@example.com',
        'action' => 'modified',
        'key' => 'database.password',
        'old_value' => 'old_secret',
        'new_value' => 'new_secret'
      )
      
      # Check the added entry
      added_entry = entries.find { |e| e['action'] == 'added' }
      expect(added_entry).to include(
        'timestamp' => '2025-01-15T10:30:00Z',
        'user_name' => 'John Doe',
        'user_email' => 'john@example.com',
        'action' => 'added',
        'key' => 'api_key',
        'old_value' => nil,
        'new_value' => 'added_key'
      )
    end

    it 'appends to existing log file' do
      # First audit
      auditor.audit_changes("", "key1: value1")
      
      # Second audit 
      auditor.audit_changes("key1: value1", "key1: value1\nkey2: value2")
      
      log_file = File.join(test_log_dir, 'test.json')
      entries = JSON.parse(File.read(log_file))
      expect(entries.size).to eq(2)
    end

    it 'does nothing when no changes are detected' do
      auditor.audit_changes(old_content, old_content)
      
      log_file = File.join(test_log_dir, 'test.json')
      expect(File.exist?(log_file)).to be false
    end

    context 'when git config is missing' do
      before do
        allow(auditor).to receive(:`).with('git config user.name').and_return("\n")
        allow(auditor).to receive(:`).with('git config user.email').and_return("john@example.com\n")
      end

      it 'logs git config error instead of changes' do
        auditor.audit_changes(old_content, new_content)
        
        log_file = File.join(test_log_dir, 'test.json')
        entries = JSON.parse(File.read(log_file))
        
        expect(entries.size).to eq(1)
        expect(entries.first).to include(
          'error' => 'git config is missing',
          'timestamp' => '2025-01-15T10:30:00Z'
        )
      end
    end

    context 'when git command fails' do
      before do
        allow(auditor).to receive(:`).and_raise(StandardError.new("Command failed"))
      end

      it 'logs git config error' do
        auditor.audit_changes(old_content, new_content)
        
        log_file = File.join(test_log_dir, 'test.json')
        entries = JSON.parse(File.read(log_file))
        
        expect(entries.size).to eq(1)
        expect(entries.first).to have_key('error')
      end
    end
  end

  describe '#log_git_config_error' do
    before do
      allow(Time).to receive(:now).and_return(Time.new('2025-01-15T10:30:00Z'))
    end

    it 'creates error log entry' do
      auditor.log_git_config_error
      
      log_file = File.join(test_log_dir, 'test.json')
      entries = JSON.parse(File.read(log_file))
      
      expect(entries.size).to eq(1)
      expect(entries.first).to eq({
        'error' => 'git config is missing',
        'timestamp' => '2025-01-15T10:30:00Z'
      })
    end
  end

  describe 'log file handling' do
    it 'handles corrupted JSON file gracefully' do
      log_file = File.join(test_log_dir, 'test.json')
      File.write(log_file, "invalid json content")
      
      allow(auditor).to receive(:`).with('git config user.name').and_return("John Doe\n")
      allow(auditor).to receive(:`).with('git config user.email').and_return("john@example.com\n")
      
      auditor.audit_changes("", "key: value")
      
      entries = JSON.parse(File.read(log_file))
      expect(entries.size).to eq(1) # Should start fresh, ignoring corrupted content
    end

    it 'creates different log files for different environments' do
      dev_auditor = described_class.new('development', test_log_dir)
      prod_auditor = described_class.new('production', test_log_dir)
      
      [dev_auditor, prod_auditor].each do |aud|
        allow(aud).to receive(:`).with('git config user.name').and_return("John Doe\n")
        allow(aud).to receive(:`).with('git config user.email').and_return("john@example.com\n")
      end
      
      dev_auditor.audit_changes("", "dev_key: value")
      prod_auditor.audit_changes("", "prod_key: value") 
      
      expect(File.exist?(File.join(test_log_dir, 'development.json'))).to be true
      expect(File.exist?(File.join(test_log_dir, 'production.json'))).to be true
      
      dev_entries = JSON.parse(File.read(File.join(test_log_dir, 'development.json')))
      prod_entries = JSON.parse(File.read(File.join(test_log_dir, 'production.json')))
      
      expect(dev_entries.first['key']).to eq('dev_key')
      expect(prod_entries.first['key']).to eq('prod_key')
    end
  end
end