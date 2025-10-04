# frozen_string_literal: true

require_relative "lib/rails_credentials_auditor/version"

Gem::Specification.new do |spec|
  spec.name = "rails_credentials_auditor"
  spec.version = RailsCredentialsAuditor::VERSION
  spec.authors = ["Moiz Ali"]
  spec.email = ["amoiz4142@gmail.com"]

  spec.summary = "Audit Rails credentials changes with detailed logging"
  spec.description = "Track additions, modifications, and deletions of Rails credentials with user attribution and timestamps"
  spec.homepage = "https://github.com/Moiz1524/rails_credentials_auditor"
  spec.license = "MIT"
  spec.required_ruby_version = ">= 2.7.0"

  spec.metadata["homepage_uri"] = spec.homepage
  spec.metadata["source_code_uri"] = spec.homepage
  spec.metadata["changelog_uri"] = "#{spec.homepage}/blob/main/CHANGELOG.md"

  # Specify which files should be added to the gem when it is released.
  spec.files = Dir.chdir(__dir__) do
    `git ls-files -z`.split("\x0").reject do |f|
      (File.expand_path(f) == __FILE__) || 
      f == "rails_credentials_auditor-0.0.0.gem" || 
      f.start_with?(*%w[bin/ test/ spec/ features/ .git])
    end
  end
  spec.bindir = "exe"
  spec.executables = spec.files.grep(%r{\Aexe/}) { |f| File.basename(f) }
  spec.require_paths = ["lib"]

  # Dependencies
  spec.add_dependency "rails", ">= 6.0"
  
  # Development dependencies
  spec.add_development_dependency "rspec", "~> 3.12"
  spec.add_development_dependency "rspec-rails", "~> 6.0"
  spec.add_development_dependency "rails", "~> 7.0"
  spec.add_development_dependency "pg", "~> 1.1"
  spec.add_development_dependency "rake", "~> 13.0"
end