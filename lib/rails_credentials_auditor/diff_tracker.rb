require "yaml"

module RailsCredentialsAuditor
  class DiffTracker
    def track_changes(old_content, new_content)
      old_data = parse_yaml(old_content)
      new_data = parse_yaml(new_content)
  
      changes = []
  
      all_keys = collect_all_keys(old_data, new_data)
  
      all_keys.each do |key_path|
        old_value = get_nested_value(old_data, key_path)
        new_value = get_nested_value(new_data, key_path)

        next if old_value == new_value
  
        if old_value.nil? && !new_value.nil?
          changes << {
            action: "added",
            key: key_path,
            old_value: nil,
            new_value: new_value
          }
        elsif !old_value.nil? && new_value.nil?
          changes << {
            action: "deleted",
            key: key_path,
            old_value: old_value,
            new_value: nil
          }
        elsif !old_value.nil? && !new_value.nil?
          changes << {
            action: "modified",
            key: key_path,
            old_value: old_value,
            new_value: new_value
          }
        end
      end
  
      changes
    end
  
    def parse_yaml(content)
      return {} if content.nil? || content.strip.empty?
  
      begin
        YAML.safe_load(content) || {}
      rescue Psych::SyntaxError
        {}
      end
    end
  
    def collect_all_keys(*hashes)
      all_keys = Set.new
  
      hashes.each do |hash|
        next unless hash.is_a?(Hash)
        collect_keys_recursive(hash, "", all_keys)
      end
  
      all_keys.to_a.sort
    end
  
    def collect_keys_recursive(hash, prefix, keys_set)
      hash.each do |key, value|
        current_path = prefix.empty? ? key.to_s : "#{prefix}.#{key}"
  
        if value.is_a?(Hash) && !value.empty?
          collect_keys_recursive(value, current_path, keys_set)
        else
          keys_set << current_path
        end
      end
    end
  
    def get_nested_value(hash, key_path)
      return nil unless hash.is_a?(Hash)
  
      keys = key_path.split(".")
      current = hash
  
      keys.each do |key|
        return nil unless (current.is_a?(Hash) && current.key?(key)) || current.key?(key.to_sym)
        current = current[key] || current[key.to_sym]
      end
  
      current
    end
  end
end