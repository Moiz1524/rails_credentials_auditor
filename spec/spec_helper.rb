# frozen_string_literal: true

require "bundler/setup"
# require "rails_credentials_auditor"

RSpec.configure do |config|
  # Enable flags like --only-failures and --next-failure
  config.example_status_persistence_file_path = ".rspec_status"

  # Disable RSpec exposing methods globally on `Module` and `main`
  config.disable_monkey_patching!

  config.expect_with :rspec do |c|
    c.syntax = :expect
  end

  # Clean up any test files created during specs
  config.after(:each) do
    # Clean up test files if any were created
    test_log_dir = File.join(Dir.pwd, 'spec', 'tmp', 'log')
    FileUtils.rm_rf(test_log_dir) if Dir.exist?(test_log_dir)
  end
end