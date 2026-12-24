# frozen_string_literal: true

Gem::Specification.new do |spec|
  spec.name          = "geocodingapi"
  spec.version       = "0.1.0"
  spec.authors       = ["Abi Pal"]
  spec.email         = ["abipal@geocodingapi.dev"]

  spec.summary       = "Official zero-dependency Ruby client for GeocodingAPI.dev (forward, reverse, autocomplete, and OpenStreetMap POI search)."
  spec.description   = "Zero-dependency Ruby SDK for GeocodingAPI.dev v1 REST endpoints across 250+ countries, returning structured address components, calibrated confidence (0..1), and match_quality ('primary' vs 'coarse_fallback')."
  spec.homepage      = "https://www.geocodingapi.dev"
  spec.license       = "MIT"
  spec.required_ruby_version = ">= 2.6.0"

  spec.metadata["homepage_uri"]      = spec.homepage
  spec.metadata["source_code_uri"]   = "https://github.com/geocodingapidev/geocodingapi-ruby"
  spec.metadata["documentation_uri"] = "https://www.rubydoc.info/gems/geocodingapi"
  spec.metadata["bug_tracker_uri"]   = "https://github.com/geocodingapidev/geocodingapi-ruby/issues"
  spec.metadata["rubygems_mfa_required"] = "true"

  spec.files         = Dir["lib/**/*.rb", "README.md", "LICENSE"]
  spec.require_paths = ["lib"]
end
