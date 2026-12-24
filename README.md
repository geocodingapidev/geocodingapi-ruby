# geocodingapi-ruby

[![Gem Version](https://badge.fury.io/rb/geocodingapi.svg)](https://rubygems.org/gems/geocodingapi)
[![Documentation](https://img.shields.io/badge/docs-rubydoc.info-blue.svg)](https://www.rubydoc.info/gems/geocodingapi)
[![CI](https://github.com/geocodingapidev/geocodingapi-ruby/actions/workflows/ci.yml/badge.svg)](https://github.com/geocodingapidev/geocodingapi-ruby/actions/workflows/ci.yml)
[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)

Official zero-dependency Ruby client for **[GeocodingAPI.dev](https://www.geocodingapi.dev)** — global forward geocoding, reverse geocoding, address autocomplete, and OpenStreetMap point-of-interest search across 250+ countries.

## Installation

```bash
gem install geocodingapi
```

Or in your `Gemfile`:

```ruby
gem "geocodingapi", "~> 0.1"
```

Create a free `gapi_` API key (`1,000 calls/day` free, no credit card required) at **[https://www.geocodingapi.dev/dashboard](https://www.geocodingapi.dev/dashboard)**.

## Quickstart

```ruby
require "geocodingapi"

client = GeocodingAPI::Client.new(ENV.fetch("GEOCODING_API_KEY"))

resp = client.geocode("10 Downing Street, London SW1A 2AA", country: "GB")
if resp.top
  puts "#{resp.top.lat}, #{resp.top.lon} (#{resp.top.match_quality}) — #{resp.top.formatted}"
end
```

## Links

- RubyDoc API Docs: [https://www.rubydoc.info/gems/geocodingapi](https://www.rubydoc.info/gems/geocodingapi)
- RubyGems Package: [https://rubygems.org/gems/geocodingapi](https://rubygems.org/gems/geocodingapi)
- REST API Reference: [https://www.geocodingapi.dev/docs](https://www.geocodingapi.dev/docs)
- OpenAPI 3.0 Spec: [https://www.geocodingapi.dev/openapi.yaml](https://www.geocodingapi.dev/openapi.yaml)
- MCP Server: [https://github.com/geocodingapidev/geocodingapi-mcp](https://github.com/geocodingapidev/geocodingapi-mcp)

## License

MIT — see [LICENSE](LICENSE).
