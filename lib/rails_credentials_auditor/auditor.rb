# frozen_string_literal: true

require 'json'
require 'fileutils'
require_relative 'diff_tracker'

module RailsCredentialsAuditor
  class Auditor
    attr_reader :environment, :log_dir

    def initialize(environment = 'development', log_dir = nil)
      @environment = environment
      @log_dir = log_dir || default_log_dir
      @diff_tracker = DiffTracker.new
      ensure_log_directory_exists
    end

    # Main method to audit credentials changes
    def audit_changes(old_content, new_content)
      changes = @diff_tracker.track_changes(old_content, new_content)
      return if changes.empty?

      user_info = get_git_user_info
      log_entries = create_log_entries(changes, user_info)
      write_to_log_file(log_entries)
    end

    # Log error when git config is missing
    def log_git_config_error
      error_entry = {
        error: "git config is missing",
        timestamp: current_timestamp
      }
      write_to_log_file([error_entry])
    end

    private

    def default_log_dir
      if defined?(Rails) && Rails.root
        Rails.root.join('log')
      else
        File.join(Dir.pwd, 'log')
      end
    end

    def ensure_log_directory_exists
      FileUtils.mkdir_p(@log_dir) unless Dir.exist?(@log_dir)
    end

    def get_git_user_info
      begin
        name = `git config user.name`.strip
        email = `git config user.email`.strip
        
        if name.empty? || email.empty?
          return nil
        end

        { name: name, email: email }
      rescue => e
        puts e.message
        nil
      end
    end

    def create_log_entries(changes, user_info)
      timestamp = current_timestamp
      
      if user_info.nil?
        return [{
          error: "git config is missing",
          timestamp: timestamp
        }]
      end

      changes.map do |change|
        {
          timestamp: timestamp,
          user_name: user_info[:name],
          user_email: user_info[:email],
          action: change[:action],
          key: change[:key],
          old_value: change[:old_value],
          new_value: change[:new_value]
        }
      end
    end

    def write_to_log_file(entries)
      log_file_path = File.join(@log_dir, "#{@environment}.json")
      
      existing_entries = read_existing_entries(log_file_path)
      all_entries = existing_entries + entries
      
      File.write(log_file_path, JSON.pretty_generate(all_entries))
    end

    def read_existing_entries(log_file_path)
      return [] unless File.exist?(log_file_path)
      
      begin
        content = File.read(log_file_path)
        return [] if content.strip.empty?
        JSON.parse(content)
      rescue JSON::ParserError
        # If file is corrupted, start fresh
        []
      end
    end

    def current_timestamp
      Time.now.utc.strftime('%Y-%m-%dT%H:%M:%SZ')
    end

    def log_file_path
      File.join(@log_dir, "#{@environment}.json")
    end
  end
end