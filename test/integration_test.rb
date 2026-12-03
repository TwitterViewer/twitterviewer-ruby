# frozen_string_literal: true

require "test_helper"

# Runs only when TWITTERVIEWER_BASE_URL and TWITTERVIEWER_API_KEY are both set. Costs a few credits.
class IntegrationTest < Minitest::Test
  LIVE = [ENV.fetch("TWITTERVIEWER_BASE_URL", nil), ENV.fetch("TWITTERVIEWER_API_KEY", nil)].none? { |v| v.to_s.empty? }

  def setup
    super
    skip "Set TWITTERVIEWER_BASE_URL and TWITTERVIEWER_API_KEY to run integration tests" unless LIVE

    WebMock.allow_net_connect!
    @client = TwitterViewer::Client.new
  end

  def teardown
    WebMock.disable_net_connect!
    super
  end

  def test_credits
    assert_operator @client.credits.total, :>=, 0
  end

  def test_convert
    refute_empty @client.convert_to_text("https://x.com/jack/status/20").body
    refute_empty @client.convert("https://x.com/jack/status/20").posts
  end

  def test_invalid_key
    client = TwitterViewer::Client.new(api_key: "tv_live_#{'0' * 32}")

    e = assert_raises(TwitterViewer::APIError) { client.credits }

    assert_equal TwitterViewer::ErrorCode::UNAUTHORIZED, e.code
  end
end
