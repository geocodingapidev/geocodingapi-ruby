# frozen_string_literal: true

require "json"
require "net/http"
require "uri"

# Official zero-dependency Ruby client for https://www.geocodingapi.dev.
#
# @example Forward geocoding
#   client = GeocodingAPI::Client.new(ENV.fetch("GEOCODING_API_KEY"))
#   resp = client.geocode("10 Downing Street, London SW1A 2AA", country: "GB")
#   puts "#{resp.top.lat}, #{resp.top.lon} (#{resp.top.match_quality})" if resp.top
module GeocodingAPI
  # Package version string.
  VERSION = "0.1.0"

  # Default production v1 base URL for GeocodingAPI.dev.
  DEFAULT_BASE_URL = "https://api.geocodingapi.dev"

  # Raised when GeocodingAPI.dev returns a non-2xx HTTP response.
  class APIError < StandardError
    # @return [Integer] HTTP status code (e.g. 400, 401, 429, 503)
    attr_reader :status_code

    # @return [String] Machine-readable error code (e.g. "invalid_api_key")
    attr_reader :code

    # @return [String, nil] Server X-Request-Id header when available
    attr_reader :request_id

    def initialize(status_code, code, message, request_id = nil)
      super("GeocodingAPI HTTP #{status_code} (#{code}): #{message}")
      @status_code = status_code
      @code = code
      @request_id = request_id
    end
  end

  # Parsed postal and administrative address fields.
  Components = Struct.new(
    :name,
    :house_number,
    :street,
    :city,
    :state,
    :postcode,
    :country,
    :country_code,
    keyword_init: true
  ) do
    # @param raw [Hash] decoded JSON components map
    # @return [GeocodingAPI::Components]
    def self.from_hash(raw)
      h = raw || {}
      new(
        name: (h["name"] || "").to_s,
        house_number: h["house_number"],
        street: h["street"],
        city: h["city"],
        state: h["state"],
        postcode: h["postcode"],
        country: h["country"],
        country_code: (h["country_code"] || "").to_s
      )
    end
  end

  # A single geocoded, reverse-geocoded, or autocompleted location candidate.
  Result = Struct.new(
    :formatted,
    :lat,
    :lon,
    :type,
    :confidence,
    :match_quality,
    :components,
    keyword_init: true
  ) do
    # @return [Boolean] true when match_quality is "primary"
    def primary?
      match_quality == "primary"
    end

    # @return [Boolean] true when match_quality is "coarse_fallback"
    def coarse_fallback?
      match_quality == "coarse_fallback"
    end

    # @param raw [Hash] decoded JSON result object
    # @return [GeocodingAPI::Result]
    def self.from_hash(raw)
      conf = raw["confidence"]
      new(
        formatted: (raw["formatted"] || "").to_s,
        lat: Float(raw.fetch("lat")),
        lon: Float(raw.fetch("lon")),
        type: (raw["type"] || "").to_s,
        confidence: conf.nil? ? nil : Float(conf),
        match_quality: (raw["match_quality"] || "primary").to_s,
        components: Components.from_hash(raw["components"])
      )
    end
  end

  # Quota and edge-cache metadata parsed from HTTP response headers.
  RateLimitMeta = Struct.new(:limit, :remaining, :cache, :request_id, keyword_init: true)

  # Standard response envelope returned by forward, reverse, and autocomplete lookups.
  Response = Struct.new(:ok, :request_id, :count, :results, :meta, keyword_init: true) do
    # @return [GeocodingAPI::Result, nil] highest-ranked candidate if present
    def top
      results.first
    end
  end

  # Thread-safe zero-dependency HTTP client for GeocodingAPI.dev v1 endpoints.
  class Client
    # @return [String] API base URL
    attr_reader :base_url

    # Construct a new client authenticated with a `gapi_` API key.
    # Free keys (`1,000 calls/day`, no credit card) can be minted at
    # https://www.geocodingapi.dev/dashboard.
    #
    # @param api_key [String] your `gapi_` API key
    # @param base_url [String] API base URL
    # @param timeout [Numeric] open/read timeout in seconds
    # @param max_retries [Integer] max retries on HTTP 429 or 5xx responses
    def initialize(api_key, base_url: DEFAULT_BASE_URL, timeout: 10, max_retries: 2)
      @api_key = (api_key || "").strip
      @base_url = (base_url || DEFAULT_BASE_URL).sub(%r{/+\z}, "")
      @timeout = timeout
      @max_retries = [[max_retries.to_i, 0].max, 5].min
    end

    # Forward geocode a street address, postal code, city, or landmark (`GET /v1/geocode`).
    #
    # @param q [String] address or place query
    # @param country [String, nil] optional ISO 3166-1 alpha-2 country code filter
    # @param limit [Integer] maximum candidates returned (1..50)
    # @param lang [String, nil] optional language tag
    # @param lat [Float, nil] optional proximity bias latitude
    # @param lon [Float, nil] optional proximity bias longitude
    # @return [GeocodingAPI::Response]
    def geocode(q, country: nil, limit: 1, lang: nil, lat: nil, lon: nil)
      query = (q || "").strip
      raise ArgumentError, "q is required" if query.empty?

      data, meta = get_json("/v1/geocode", {
        q: query,
        country: country ? country.to_s.strip.upcase : nil,
        limit: limit,
        lang: lang,
        lat: lat,
        lon: lon
      })
      build_response(data, meta)
    end

    # Low-latency address and place typeahead suggestions (`GET /v1/autocomplete`).
    #
    # @param q [String] partial address or place prefix
    # @param country [String, nil] optional ISO-2 country filter
    # @param limit [Integer] maximum candidates returned (1..20)
    # @param lat [Float, nil] optional proximity bias latitude
    # @param lon [Float, nil] optional proximity bias longitude
    # @param radius [Integer, nil] optional search bias radius in meters
    # @return [GeocodingAPI::Response]
    def autocomplete(q, country: nil, limit: 5, lat: nil, lon: nil, radius: nil)
      query = (q || "").strip
      raise ArgumentError, "q is required" if query.empty?

      data, meta = get_json("/v1/autocomplete", {
        q: query,
        country: country ? country.to_s.strip.upcase : nil,
        limit: limit,
        lat: lat,
        lon: lon,
        radius: radius
      })
      build_response(data, meta)
    end

    # Reverse geocode WGS84 decimal latitude and longitude (`GET /v1/reverse`).
    #
    # @param lat [Numeric] WGS84 decimal latitude (-90..90)
    # @param lon [Numeric] WGS84 decimal longitude (-180..180)
    # @param limit [Integer] maximum candidates returned (1..50)
    # @param lang [String, nil] optional language tag
    # @return [GeocodingAPI::Response]
    def reverse(lat, lon, limit: 1, lang: nil)
      data, meta = get_json("/v1/reverse", {
        lat: Float(lat),
        lon: Float(lon),
        limit: limit,
        lang: lang
      })
      build_response(data, meta)
    end

    # Search OpenStreetMap points of interest (`GET /v1/places/search`).
    #
    # @return [Hash] parsed JSON response
    def search_places(q, category: nil, country: nil, lat: nil, lon: nil, limit: 10)
      query = (q || "").strip
      raise ArgumentError, "q is required" if query.empty?

      data, = get_json("/v1/places/search", {
        q: query,
        category: category,
        country: country ? country.to_s.strip.upcase : nil,
        lat: lat,
        lon: lon,
        limit: limit
      })
      data
    end

    # Find nearby points of interest within a meter radius (`GET /v1/places/nearby`).
    #
    # @return [Hash] parsed JSON response
    def nearby_places(lat, lon, radius: 1000, category: nil, limit: 10)
      data, = get_json("/v1/places/nearby", {
        lat: Float(lat),
        lon: Float(lon),
        radius: Integer(radius),
        category: category,
        limit: limit
      })
      data
    end

    # List supported OpenStreetMap POI category slugs (`GET /v1/places/categories`).
    #
    # @return [Hash] parsed JSON response
    def list_place_categories
      data, = get_json("/v1/places/categories", {})
      data
    end

    private

    def build_response(data, meta)
      raw_list = data["results"] || []
      mapped = raw_list.map { |item| Result.from_hash(item) }
      Response.new(
        ok: data.fetch("ok", true),
        request_id: (data["request_id"] || meta.request_id || "").to_s,
        count: Integer(data["count"] || mapped.length),
        results: mapped,
        meta: meta
      )
    end

    def get_json(path, params)
      compact = {}
      params.each do |k, v|
        next if v.nil? || v.to_s.empty?

        compact[k.to_s] = v.to_s
      end

      uri = URI.parse("#{@base_url}#{path}")
      uri.query = URI.encode_www_form(compact) unless compact.empty?

      attempt = 0
      loop do
        req = Net::HTTP::Get.new(uri)
        req["Accept"] = "application/json"
        req["User-Agent"] = "geocodingapi-ruby/#{VERSION}"
        req["X-Api-Key"] = @api_key unless @api_key.empty?

        res = Net::HTTP.start(
          uri.hostname,
          uri.port,
          use_ssl: uri.scheme == "https",
          open_timeout: @timeout,
          read_timeout: @timeout
        ) { |http| http.request(req) }

        code_i = res.code.to_i
        meta = extract_meta(res)

        if code_i >= 200 && code_i < 300
          return [JSON.parse(res.body), meta]
        end

        if (code_i == 429 || code_i >= 500) && attempt < @max_retries
          attempt += 1
          sleep([2.0, 0.15 * (2**(attempt - 1))].min)
          next
        end

        err_code = "http_#{code_i}"
        err_msg = res.body.to_s.strip
        begin
          parsed = JSON.parse(res.body.to_s)
          if parsed.is_a?(Hash)
            err_code = parsed["error"].to_s unless parsed["error"].to_s.empty?
            err_msg = parsed["message"].to_s unless parsed["message"].to_s.empty?
          end
        rescue JSON::ParserError
          # keep raw fallback
        end
        err_msg = res.message if err_msg.empty?
        raise APIError.new(code_i, err_code, err_msg, meta.request_id)
      end
    end

    def extract_meta(res)
      lim = res["x-ratelimit-limit"]
      rem = res["x-ratelimit-remaining"]
      RateLimitMeta.new(
        limit: lim && !lim.empty? ? lim.to_i : nil,
        remaining: rem && !rem.empty? ? rem.to_i : nil,
        cache: res["x-cache"],
        request_id: res["x-request-id"]
      )
    end
  end
end
