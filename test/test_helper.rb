# frozen_string_literal: true

require "minitest/autorun"
require "webmock/minitest"
require "tmpdir"
require "twitterviewer"

module Fixtures
  module_function

  def user_lite
    {
      "id" => "11348282", "handle" => "NASA", "name" => "NASA", "avatarUrl" => nil, "verified" => true,
      "verifiedType" => "government", "protected" => false
    }
  end

  def user
    user_lite.merge(
      "bannerUrl" => nil, "bio" => "Exploring", "location" => "Earth", "website" => "https://nasa.gov",
      "followers" => 90_000_000, "following" => 100, "postsCount" => 70_000, "likesCount" => nil,
      "mediaCount" => 25_000, "createdAt" => "2007-12-19T20:20:32.000Z", "pinnedTweetIds" => ["1"]
    )
  end

  def tweet(quoting: true)
    {
      "id" => "20", "url" => "https://x.com/NASA/status/20", "author" => user_lite, "text" => "Hello 🚀",
      "lang" => "en", "createdAt" => "2026-11-30T10:00:00.000Z", "replyCount" => 1, "repostCount" => 2,
      "likeCount" => 3, "quoteCount" => 0, "bookmarkCount" => nil, "viewCount" => 100,
      "media" => [{
        "id" => "m1", "kind" => "video", "url" => "https://pbs.twimg.com/c.jpg", "width" => 1280,
        "height" => 720, "altText" => nil, "durationMs" => 1500,
        "variants" => [{
          "url" => "https://video.twimg.com/v.mp4", "contentType" => "video/mp4", "bitrate" => 832_000,
          "width" => 640, "height" => 360
        }]
      }],
      "quoted" => quoting ? tweet(quoting: false) : nil,
      "repostedBy" => nil, "inReplyTo" => { "tweetId" => "19", "handle" => "NASA" }, "conversationId" => "19",
      "pinned" => false,
      "article" => { "id" => "a1", "title" => "T", "markdown" => "# T", "coverUrl" => nil, "url" => "https://x.com/a" },
      "poll" => {
        "options" => [{ "label" => "Yes", "votes" => 5 }], "totalVotes" => 5,
        "endsAt" => "2026-12-02T00:00:00Z", "ended" => false
      },
      "card" => {
        "url" => "https://example.com", "title" => "Example", "description" => nil, "domain" => "example.com",
        "imageUrl" => nil
      },
      "someFutureField" => true
    }
  end

  def convert_result
    {
      "kind" => "thread", "title" => "Hello", "sourceUrl" => "https://x.com/NASA/status/20", "author" => user,
      "markdown" => "# Hello", "text" => "Hello", "posts" => [tweet], "replies" => [], "postsReturned" => 2,
      "wordCount" => 1, "credits" => { "charged" => 2, "remaining" => 48 }
    }
  end

  def replies_result
    {
      "sourceUrl" => "https://x.com/NASA/status/20", "replies" => [tweet(quoting: false)], "postsReturned" => 1,
      "credits" => { "charged" => 1, "remaining" => 45 }
    }
  end

  def credit_balance
    {
      "total" => 3045, "unlimited" => false,
      "plan" => { "remaining" => 3000, "granted" => 3000, "expiresAt" => "2027-01-01T00:00:00Z" },
      "purchased" => { "remaining" => 45 }
    }
  end
end

module ClientHelpers
  BASE = "https://api.test"
  KEY = "tv_live_00000000000000000000000000000000"

  def setup
    super
    @sleeps = []
  end

  def client(**options)
    TwitterViewer::Client.new(api_key: KEY, base_url: "#{BASE}/", sleeper: ->(s) { @sleeps << s }, **options)
  end

  def json(body, status: 200, headers: {})
    { status: status, body: JSON.generate(body), headers: { "content-type" => "application/json" }.merge(headers) }
  end

  def error(status, code, retry_after_sec: nil, details: nil)
    body = { "code" => code, "message" => "Nope", "retryAfterSec" => retry_after_sec, "details" => details }.compact
    json({ "error" => body }, status: status)
  end
end
