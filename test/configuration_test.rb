# frozen_string_literal: true

require "test_helper"

class ConfigurationTest < Minitest::Test
  include ClientHelpers

  VARIABLES = %w[TWITTERVIEWER_API_KEY TWITTERVIEWER_BASE_URL].freeze

  def setup
    super
    @saved = VARIABLES.to_h { |name| [name, ENV.delete(name)] }
  end

  def teardown
    @saved.each { |name, value| ENV[name] = value }
    super
  end

  def test_reads_the_environment
    ENV["TWITTERVIEWER_API_KEY"] = "tv_live_env"
    ENV["TWITTERVIEWER_BASE_URL"] = "http://localhost:3400"
    stub = stub_request(:get, "http://localhost:3400/api/v1/credits")
           .with(headers: { "authorization" => "Bearer tv_live_env" })
           .to_return(json(Fixtures.credit_balance))

    TwitterViewer::Client.new.credits

    assert_requested stub
  end

  def test_defaults
    client = TwitterViewer::Client.new(api_key: KEY)

    assert_equal "https://twitterviewer.ai", client.base_url
    assert_equal 90, client.timeout
    assert_equal 2, client.max_retries
    refute_includes client.inspect, KEY
  end

  def test_rejects_bad_configuration
    assert_raises(ArgumentError) { TwitterViewer::Client.new }
    assert_raises(ArgumentError) { TwitterViewer::Client.new(api_key: KEY, timeout: 0) }
    assert_raises(ArgumentError) { TwitterViewer::Client.new(api_key: KEY, max_retries: -1) }
    assert_raises(ArgumentError) { TwitterViewer::Client.new(api_key: KEY, base_url: "localhost:3400") }
  end
end
