# frozen_string_literal: true

require_relative "lib/twitterviewer/version"

Gem::Specification.new do |spec|
  spec.name = "twitterviewer"
  spec.version = TwitterViewer::VERSION
  spec.authors = ["TwitterViewer"]
  spec.email = ["support@twitterviewer.ai"]

  spec.summary = "Official Ruby client for the TwitterViewer API."
  spec.description = "Read public X (Twitter) posts, threads, profiles and replies " \
                     "as JSON, Markdown, text or PDF. Uses only the Ruby standard library."
  spec.homepage = "https://twitterviewer.ai"
  spec.license = "MIT"
  spec.required_ruby_version = ">= 3.1"

  spec.metadata = {
    "homepage_uri" => spec.homepage,
    "source_code_uri" => "https://github.com/TwitterViewer/twitterviewer-ruby",
    "bug_tracker_uri" => "https://github.com/TwitterViewer/twitterviewer-ruby/issues",
    "documentation_uri" => "https://twitterviewer.ai/docs/api",
    "rubygems_mfa_required" => "true"
  }

  spec.files = Dir["lib/**/*.rb", "README.md", "LICENSE"]
  spec.require_paths = ["lib"]
end
