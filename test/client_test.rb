# frozen_string_literal: true

require "minitest/autorun"
require "socket"
require "geocodingapi"

class ClientTest < Minitest::Test
  def setup
    @server = TCPServer.new("127.0.0.1", 0)
    @port = @server.addr[1]
    @transient_hits = 0
    @thread = Thread.new do
      loop do
        sock = @server.accept
        lines = []
        while (line = sock.gets) && line != "\r\n"
          lines << line
        end
        first = lines.first.to_s
        valid_key = lines.any? { |l| l.strip.casecmp("x-api-key: gapi_valid").zero? }

        if first.include?("/v1/places/categories")
          body = '{"count":1,"source":"osm_tags","categories":[{"category":"cafe","osm_tag":"amenity:cafe"}]}'
          write_http(sock, "200 OK", body)
        elsif !valid_key
          body = '{"ok":false,"error":"invalid_api_key","message":"Invalid API key format."}'
          write_http(sock, "401 Unauthorized", body, "X-Request-Id: err-401\r\n")
        elsif first.include?("RETRY_ME") && @transient_hits < 1
          @transient_hits += 1
          write_http(sock, "503 Service Unavailable", '{"ok":false,"error":"upstream_unavailable","message":"Retry"}')
        else
          body = '{"ok":true,"request_id":"req-rb-1","count":1,"results":[{"formatted":"10 Downing Street, London, SW1A 2AA, GB","lat":51.503396,"lon":-0.12764,"type":"house","confidence":0.9912,"match_quality":"primary","components":{"name":"10 Downing Street","house_number":"10","street":"Downing Street","city":"London","postcode":"SW1A 2AA","country":"United Kingdom","country_code":"GB"}}]}'
          hdrs = "X-RateLimit-Limit: 1000\r\nX-RateLimit-Remaining: 999\r\nX-Cache: HIT\r\nX-Request-Id: req-rb-1\r\n"
          write_http(sock, "200 OK", body, hdrs)
        end
        sock.close
      rescue IOError
        break
      end
    end
  end

  def teardown
    @server.close
    @thread.kill
  end

  def write_http(sock, status, body, extra = "")
    sock.write("HTTP/1.1 #{status}\r\nContent-Type: application/json\r\n#{extra}Content-Length: #{body.bytesize}\r\nConnection: close\r\n\r\n#{body}")
  end

  def test_geocode_reverse_retry_and_errors
    base = "http://127.0.0.1:#{@port}"
    client = GeocodingAPI::Client.new("gapi_valid", base_url: base, max_retries: 2)

    res = client.geocode("10 Downing Street", country: "gb")
    assert res.top.primary?
    assert_equal "SW1A 2AA", res.top.components.postcode
    assert_equal 1000, res.meta.limit
    assert_equal 999, res.meta.remaining

    retried = client.geocode("RETRY_ME", country: "GB")
    assert_equal "GB", retried.top.components.country_code

    rev = client.reverse(51.503396, -0.12764)
    assert_equal 1, rev.count

    cats = client.list_place_categories
    assert_equal "cafe", cats["categories"][0]["category"]

    bad = GeocodingAPI::Client.new("wrong", base_url: base, max_retries: 0)
    err = assert_raises(GeocodingAPI::APIError) { bad.geocode("Berlin") }
    assert_equal 401, err.status_code
    assert_equal "invalid_api_key", err.code
  end
end
