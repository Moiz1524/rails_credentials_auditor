# frozen_string_literal: true

require 'spec_helper'
require 'rails_credentials_auditor/diff_tracker'

RSpec.describe RailsCredentialsAuditor::DiffTracker do
  let(:tracker) { described_class.new }

  describe '#track_changes' do
    context 'when adding new credentials' do
      let(:old_content) { "" }
      let(:new_content) do
        <<~YAML
          database:
            password: secret123
          api_key: abc123
        YAML
      end

      it 'detects additions correctly' do
        changes = tracker.track_changes(old_content, new_content)
        
        expect(changes).to contain_exactly(
          {
            action: "added",
            key: "api_key",
            old_value: nil,
            new_value: "abc123"
          },
          {
            action: "added", 
            key: "database.password",
            old_value: nil,
            new_value: "secret123"
          }
        )
      end
    end

    context 'when modifying existing credentials' do
      let(:old_content) do
        <<~YAML
          database:
            password: old_secret
            host: localhost
          api_key: old_key
        YAML
      end

      let(:new_content) do
        <<~YAML
          database:
            password: new_secret
            host: localhost
          api_key: new_key
        YAML
      end

      it 'detects modifications correctly' do
        changes = tracker.track_changes(old_content, new_content)
        
        expect(changes).to contain_exactly(
          {
            action: "modified",
            key: "api_key", 
            old_value: "old_key",
            new_value: "new_key"
          },
          {
            action: "modified",
            key: "database.password",
            old_value: "old_secret", 
            new_value: "new_secret"
          }
        )
      end
    end

    context 'when deleting credentials' do
      let(:old_content) do
        <<~YAML
          database:
            password: secret123
            host: localhost
          api_key: abc123
          redis_url: redis://localhost
        YAML
      end

      let(:new_content) do
        <<~YAML
          database:
            host: localhost
          redis_url: redis://localhost
        YAML
      end

      it 'detects deletions correctly' do
        changes = tracker.track_changes(old_content, new_content)
        
        expect(changes).to contain_exactly(
          {
            action: "deleted",
            key: "api_key",
            old_value: "abc123",
            new_value: nil
          },
          {
            action: "deleted",
            key: "database.password", 
            old_value: "secret123",
            new_value: nil
          }
        )
      end
    end

    context 'when mixing all types of changes' do
      let(:old_content) do
        <<~YAML
          database:
            password: old_secret
            host: localhost
          api_key: old_key
          to_be_deleted: remove_me
        YAML
      end

      let(:new_content) do
        <<~YAML
          database:
            password: new_secret
            host: localhost
            port: 5432
          api_key: old_key
          new_service: added_value
        YAML
      end

      it 'detects all types of changes correctly' do
        changes = tracker.track_changes(old_content, new_content)
        
        expect(changes).to contain_exactly(
          {
            action: "added",
            key: "database.port",
            old_value: nil,
            new_value: 5432
          },
          {
            action: "added", 
            key: "new_service",
            old_value: nil,
            new_value: "added_value"
          },
          {
            action: "deleted",
            key: "to_be_deleted",
            old_value: "remove_me",
            new_value: nil
          },
          {
            action: "modified",
            key: "database.password",
            old_value: "old_secret",
            new_value: "new_secret"
          }
        )
      end
    end

    context 'when no changes are made' do
      let(:content) do
        <<~YAML
          database:
            password: secret123
          api_key: abc123
        YAML
      end

      it 'returns empty array' do
        changes = tracker.track_changes(content, content)
        expect(changes).to be_empty
      end
    end

    context 'with invalid YAML' do
      let(:old_content) { "invalid: yaml: content:" }
      let(:new_content) { "database:\n  password: secret" }

      it 'handles invalid YAML gracefully' do
        changes = tracker.track_changes(old_content, new_content)
        
        expect(changes).to contain_exactly(
          {
            action: "added",
            key: "database.password", 
            old_value: nil,
            new_value: "secret"
          }
        )
      end
    end

    context 'with empty content' do
      it 'handles nil old content' do
        changes = tracker.track_changes(nil, "key: value")
        expect(changes).to contain_exactly(
          {
            action: "added",
            key: "key",
            old_value: nil, 
            new_value: "value"
          }
        )
      end

      it 'handles nil new content' do
        changes = tracker.track_changes("key: value", nil)
        expect(changes).to contain_exactly(
          {
            action: "deleted",
            key: "key",
            old_value: "value",
            new_value: nil
          }
        )
      end
    end
  end
end