# frozen_string_literal: true

require "test_helper"

class ClientTest < Minitest::Test
  include ClientHelpers

  def test_convert_posts_json_and_parses_the_result
    stub = stub_request(:post, "#{BASE}/api/v1/convert")
           .with(
             body: JSON.generate(
               url: "https://x.com/NASA/status/20", format: "obsidian", scope: "conversation", stats: "root",
               max: 50, replies: true, reposts: false
             ),
             headers: {
               "authorization" => "Bearer #{KEY}", "accept" => "application/json",
               "content-type" => "application/json",
               "user-agent" => "twitterviewer-ruby/#{TwitterViewer::VERSION}"
             }
           )
           .to_return(json(Fixtures.convert_result))

    result = client.convert("https://x.com/NASA/status/20", format: :obsidian, scope: :conversation,
                                                            stats: :root, max: 50, replies: true, reposts: false)

    assert_requested stub
    assert_equal "thread", result.kind
    assert_equal 2, result.credits.charged
    assert_instance_of TwitterViewer::User, result.author
    assert_equal 90_000_000, result.author.followers
    tweet = result.posts.first
    assert_equal Time.utc(2026, 11, 30, 10), tweet.created_at
    assert_equal "20", tweet.quoted.id
    assert_equal "video/mp4", tweet.media.first.variants.first.content_type
    assert_equal "Yes", tweet.poll.options.first.label
    assert_equal "19", tweet.in_reply_to.tweet_id
    assert_equal "# T", tweet.article.markdown
    assert_equal "example.com", tweet.card.domain
    assert_nil tweet.sensitive
    assert_predicate result, :frozen?
  end

  def test_convert_without_options_sends_only_the_url
    stub = stub_request(:post, "#{BASE}/api/v1/convert")
           .with(body: '{"url":"@NASA"}')
           .to_return(json(Fixtures.convert_result.merge("author" => Fixtures.user_lite)))

    result = client.convert("@NASA")

    assert_requested stub
    assert_instance_of TwitterViewer::UserLite, result.author
  end

  def test_convert_by_query_uses_get
    stub = stub_request(:get, "#{BASE}/api/v1/convert")
           .with(query: { "url" => "https://x.com/NASA", "max" => "5", "replies" => "false", "reposts" => "true" })
           .to_return(json(Fixtures.convert_result))

    client.convert_by_query("https://x.com/NASA", max: 5, replies: false, reposts: true)

    assert_requested stub
  end

  def test_convert_to_text_returns_the_body_and_headers
    stub_request(:post, "#{BASE}/api/v1/convert")
      .with(body: '{"url":"@NASA","format":"markdown"}', headers: { "accept" => "text/markdown" })
      .to_return(body: "# Hello 🚀", headers: {
                   "content-type" => "text/markdown; charset=utf-8", "x-credits-charged" => "1",
                   "x-credits-remaining" => "49", "x-ratelimit-remaining" => "9", "x-posts-returned" => "1"
                 })

    document = client.convert_to_text("@NASA")

    assert_equal "# Hello 🚀", document.body
    assert_equal Encoding::UTF_8, document.body.encoding
    assert_equal [1, 49, 9, 1], [document.credits_charged, document.credits_remaining,
                                 document.rate_limit_remaining, document.posts_returned]
    assert_nil document.filename
  end

  def test_convert_to_plain_text
    stub_request(:post, "#{BASE}/api/v1/convert")
      .to_return(body: "Hello", headers: { "content-type" => "text/plain; charset=utf-8" })

    document = client.convert_to_text("@NASA", format: :text)

    assert_equal "Hello", document.to_s
    assert_nil document.rate_limit_remaining
  end

  def test_convert_to_pdf_returns_binary
    pdf = "%PDF-1.7\n\x00\x01\xff\xfe".b
    stub = stub_request(:post, "#{BASE}/api/v1/convert")
           .with(body: '{"url":"@NASA","format":"pdf","paper":"letter"}', headers: { "accept" => "application/pdf" })
           .to_return(body: pdf, headers: {
                        "content-type" => "application/pdf", "content-disposition" => 'inline; filename="Hello.pdf"',
                        "x-credits-charged" => "2"
                      })

    document = client.convert_to_pdf("@NASA", paper: :letter)

    assert_requested stub
    assert_equal pdf, document.body
    assert_equal Encoding::BINARY, document.body.encoding
    assert_equal "Hello.pdf", document.filename
    assert_equal 2, document.credits_charged

    Dir.mktmpdir do |dir|
      path = File.join(dir, document.filename)
      document.save(path)
      assert_equal pdf, File.binread(path)
    end
  end

  def test_pdf_filename
    {
      "inline; filename=\"thread.pdf\"; filename*=UTF-8''%E5%AE%87%E5%AE%99-1.pdf" => "\u5B87\u5B99-1.pdf",
      "inline; filename*=UTF-8''..%2F..%5Cetc+1.pdf" => "..-..-etc+1.pdf",
      "inline; filename=\"a.pdf\"; filename*=UTF-8''%FF.pdf" => "a.pdf"
    }.each do |header, expected|
      stub_request(:post, "#{BASE}/api/v1/convert")
        .to_return(body: "%PDF", headers: { "content-type" => "application/pdf", "content-disposition" => header })

      assert_equal expected, client.convert_to_pdf("@NASA").filename
    end
  end

  def test_replies
    stub = stub_request(:get, "#{BASE}/api/v1/replies")
           .with(query: { "url" => "https://x.com/NASA/status/20" })
           .to_return(json(Fixtures.replies_result))

    result = client.replies("https://x.com/NASA/status/20")

    assert_requested stub
    assert_equal 1, result.replies.size
  end

  def test_credits
    stub_request(:get, "#{BASE}/api/v1/credits").to_return(json(Fixtures.credit_balance))

    balance = client.credits

    assert_equal 3045, balance.total
    assert_equal 3000, balance.plan.granted
    assert_equal 45, balance.purchased.remaining
    assert_equal 2027, balance.plan.expires_at.year
  end

  def test_swap_profile_strips_the_at_sign
    stub = stub_request(:get, "#{BASE}/api/v1/swap/NASA")
           .with(query: { "format" => "markdown", "max" => "3" })
           .to_return(body: "# NASA", headers: { "content-type" => "text/markdown; charset=utf-8" })

    assert_equal "# NASA", client.swap_profile("@NASA", max: 3).body
    assert_requested stub
  end

  def test_swap_post_as_json
    stub_request(:get, "#{BASE}/api/v1/swap/NASA/status/20")
      .with(query: { "format" => "json", "scope" => "post" })
      .to_return(json(Fixtures.convert_result))

    document = client.swap_post("NASA", 20, format: :json, scope: :post)

    assert_equal "Hello", document.to_convert_result.title
  end

  def test_markdown_document_is_not_a_convert_result
    stub_request(:get, "#{BASE}/api/v1/swap/NASA/status/20?format=markdown")
      .to_return(body: "# Hello", headers: { "content-type" => "text/markdown" })

    document = client.swap_post("NASA", "20")

    assert_raises(TwitterViewer::UnexpectedResponseError) { document.to_convert_result }
  end

  def test_errors_carry_status_code_message_and_details
    details = { "reason" => "INSUFFICIENT_CREDITS", "required" => 5, "balance" => 0 }
    stub_request(:get, "#{BASE}/api/v1/replies?url=x").to_return(error(402, "LIMIT_REACHED", details: details))

    e = assert_raises(TwitterViewer::APIError) { client.replies("x") }

    assert_equal 402, e.status
    assert_equal TwitterViewer::ErrorCode::LIMIT_REACHED, e.code
    assert_equal "Nope", e.message
    assert_nil e.retry_after_sec
    assert_equal details, e.details
    assert_requested :get, "#{BASE}/api/v1/replies?url=x", times: 1
    assert_empty @sleeps
  end

  def test_client_errors_are_not_retried
    { 400 => "INVALID_INPUT", 401 => "UNAUTHORIZED", 403 => "PROTECTED", 404 => "NOT_FOUND",
      410 => "SUSPENDED" }.each do |status, code|
      WebMock.reset!
      stub_request(:get, "#{BASE}/api/v1/credits").to_return(error(status, code))

      e = assert_raises(TwitterViewer::APIError) { client.credits }

      assert_equal [status, code], [e.status, e.code]
      assert_requested :get, "#{BASE}/api/v1/credits", times: 1
    end
  end

  def test_rate_limit_waits_for_retry_after_sec
    stub_request(:get, "#{BASE}/api/v1/credits")
      .to_return(error(429, "RATE_LIMITED", retry_after_sec: 7), json(Fixtures.credit_balance))

    assert_equal 3045, client.credits.total
    assert_equal [7], @sleeps
  end

  def test_retry_after_header_is_used_when_the_body_has_none
    stub_request(:get, "#{BASE}/api/v1/credits")
      .to_return({ status: 429, body: "slow down", headers: { "retry-after" => "3" } }, json(Fixtures.credit_balance))

    client.credits

    assert_equal [3], @sleeps
  end

  def test_long_retry_after_is_raised_instead_of_waiting
    stub_request(:get, "#{BASE}/api/v1/credits").to_return(error(429, "RATE_LIMITED", retry_after_sec: 3600))

    e = assert_raises(TwitterViewer::APIError) { client.credits }

    assert_equal 3600, e.retry_after_sec
    assert_empty @sleeps
  end

  def test_server_errors_back_off_exponentially_then_raise
    stub_request(:get, "#{BASE}/api/v1/credits")
      .to_return(error(500, "INTERNAL"), error(502, "UPSTREAM"), error(503, "SERVICE_UNAVAILABLE"))

    e = assert_raises(TwitterViewer::APIError) { client.credits }

    assert_equal 503, e.status
    assert_requested :get, "#{BASE}/api/v1/credits", times: 3
    assert_equal 2, @sleeps.size
    assert_includes 0.375..0.5, @sleeps[0]
    assert_includes 0.75..1.0, @sleeps[1]
  end

  def test_post_body_is_resent_on_retry
    stub = stub_request(:post, "#{BASE}/api/v1/convert")
           .with(body: '{"url":"@NASA"}')
           .to_return(error(502, "UPSTREAM", retry_after_sec: 1), json(Fixtures.convert_result))

    client.convert("@NASA")

    assert_requested stub, times: 2
    assert_equal [1], @sleeps
  end

  def test_network_errors_are_retried
    stub_request(:get, "#{BASE}/api/v1/credits")
      .to_raise(Errno::ECONNRESET).then.to_timeout.then.to_return(json(Fixtures.credit_balance))

    assert_equal 3045, client.credits.total
    assert_equal 2, @sleeps.size
  end

  def test_network_error_is_raised_after_the_last_retry
    stub_request(:get, "#{BASE}/api/v1/credits").to_raise(Errno::ECONNREFUSED)

    e = assert_raises(TwitterViewer::ConnectionError) { client(max_retries: 1).credits }

    assert_instance_of Errno::ECONNREFUSED, e.cause
    assert_requested :get, "#{BASE}/api/v1/credits", times: 2
  end

  def test_timeout_has_its_own_class
    stub_request(:get, "#{BASE}/api/v1/credits").to_timeout

    assert_raises(TwitterViewer::TimeoutError) { client(max_retries: 0).credits }
  end

  def test_zero_retries
    stub_request(:get, "#{BASE}/api/v1/credits").to_return(error(500, "INTERNAL"))

    assert_raises(TwitterViewer::APIError) { client(max_retries: 0).credits }
    assert_requested :get, "#{BASE}/api/v1/credits", times: 1
  end

  def test_every_operation_retries_every_transient_failure
    {
      convert: [:post, "#{BASE}/api/v1/convert", :convert_result, ->(c) { c.convert("@NASA") }],
      replies: [:get, "#{BASE}/api/v1/replies?url=u", :replies_result, ->(c) { c.replies("u") }],
      credits: [:get, "#{BASE}/api/v1/credits", :credit_balance, lambda(&:credits)]
    }.each do |name, (verb, url, fixture, call)|
      WebMock.reset!
      @sleeps.clear
      stub_request(verb, url)
        .to_raise(Errno::ECONNREFUSED).then
        .to_raise(Net::OpenTimeout).then
        .to_raise(Net::ReadTimeout).then
        .to_raise(Errno::ECONNRESET).then
        .to_raise(EOFError).then
        .to_return(
          { status: 502, body: "<html>Bad gateway</html>" },
          { status: 429, body: "slow down" },
          error(503, "SERVICE_UNAVAILABLE", retry_after_sec: 5, details: { "reason" => "IN_PROGRESS" }),
          json(Fixtures.public_send(fixture))
        )

      call.call(client(max_retries: 8))

      assert_requested verb, url, times: 9
      assert_equal [8, 5], [@sleeps.size, @sleeps.last], name
    end
  end

  def test_unsupported_is_not_retried
    stub_request(:get, "#{BASE}/api/v1/credits").to_return(error(501, "UNSUPPORTED"))

    e = assert_raises(TwitterViewer::APIError) { client.credits }

    assert_equal 501, e.status
    assert_requested :get, "#{BASE}/api/v1/credits", times: 1
  end

  def test_non_json_error_page
    stub_request(:get, "#{BASE}/api/v1/credits")
      .to_return(status: 502, body: "<html>Bad gateway</html>", headers: { "content-type" => "text/html" })

    e = assert_raises(TwitterViewer::APIError) { client(max_retries: 0).credits }

    assert_equal 502, e.status
    assert_nil e.code
    assert_equal "The API answered with HTTP 502", e.message
  end

  def test_html_on_success_is_rejected
    stub_request(:get, "#{BASE}/api/v1/credits").to_return(body: "<html></html>")
    stub_request(:post, "#{BASE}/api/v1/convert")
      .to_return(body: "<html></html>", headers: { "content-type" => "text/html" })

    assert_raises(TwitterViewer::UnexpectedResponseError) { client.credits }
    assert_raises(TwitterViewer::UnexpectedResponseError) { client.convert_to_pdf("@NASA") }
  end

  def test_missing_field_is_reported
    stub_request(:get, "#{BASE}/api/v1/credits").to_return(json({ "total" => 1 }))

    e = assert_raises(TwitterViewer::UnexpectedResponseError) { client.credits }

    assert_includes e.message, "unlimited"
  end

  def test_invalid_calls_send_nothing
    c = client
    [
      -> { c.convert("@a", format: :pdf) },
      -> { c.convert_by_query("@a", format: "pdf") },
      -> { c.convert_to_text("@a", format: :json) },
      -> { c.convert("@a", colour: "red") },
      -> { c.swap_profile("../credits") },
      -> { c.swap_post("NASA", "20/..") },
      -> { c.swap_post("NASA", "20", format: :docx) }
    ].each { |call| assert_raises(ArgumentError, &call) }
    assert_not_requested :any, /.*/
  end
end
