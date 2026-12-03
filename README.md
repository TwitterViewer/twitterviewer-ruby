# TwitterViewer for Ruby

Official Ruby client for the [TwitterViewer API](https://twitterviewer.ai/docs/api): read public X (Twitter) posts, threads, profiles and replies as JSON, Markdown, text or PDF. All access is read-only. TwitterViewer is an independent service, not the official X API.

Requires Ruby 3.1 or later. No runtime dependencies.

## Installation

```bash
gem install twitterviewer
```

or in your Gemfile:

```ruby
gem "twitterviewer"
```

## Quickstart

The API needs a Plus plan: every call from an account without it fails with `402 LIMIT_REACHED` and `details.reason` = `PLUS_REQUIRED` (API, MCP and CLI access are all part of Plus). Create an API key at <https://twitterviewer.ai/account/api> and export it as `TWITTERVIEWER_API_KEY`.

```ruby
require "twitterviewer"

client = TwitterViewer::Client.new # or Client.new(api_key: "tv_live_...")

thread = client.convert("https://x.com/jack/status/20")

puts thread.markdown
puts "charged #{thread.credits.charged}, #{thread.credits.remaining} left"
```

## Configuration

| Keyword | Default | Meaning |
| --- | --- | --- |
| `api_key:` | `TWITTERVIEWER_API_KEY` | Required. |
| `base_url:` | `TWITTERVIEWER_BASE_URL`, then `https://twitterviewer.ai` | |
| `timeout:` | `90` | Seconds allowed to connect, and for each read or write, per attempt. |
| `max_retries:` | `2` | Retries after a transient failure; see [Errors and retries](#errors-and-retries). `0` disables them. |
| `sleeper:` | `Kernel#sleep` | Called with the seconds to wait between retries. |

A client can be shared between threads. The standard `http_proxy` environment variable is honored.

## Methods

Responses are frozen objects with snake_case readers (`post.created_at` is a `Time`, `post.reply_count`, and so on).

### Convert

The argument is a link to an X post or profile, or an `@handle`. Profile links return recent posts.

```ruby
# Structured result (POST /api/v1/convert)
result = client.convert("https://x.com/jack/status/20", scope: :conversation)
result.posts.each { |post| puts "#{post.author.handle}: #{post.text}" }

# The same through GET /api/v1/convert
profile = client.convert_by_query("@NASA", max: 50, reposts: true)

# Only the document body: :markdown (default), :obsidian or :text
document = client.convert_to_text("@NASA", format: :obsidian, stats: :off)
document.save("nasa.md")

# PDF, rendered by the server
pdf = client.convert_to_pdf("https://x.com/jack/status/20", paper: :letter)
pdf.save(pdf.filename || "thread.pdf")
```

| Option | Values | Server default |
| --- | --- | --- |
| `scope:` | `:thread`, `:post`, `:conversation` (post links) | `:thread` |
| `format:` | depends on the method | |
| `stats:` | `:all`, `:root`, `:off` | `:all` |
| `max:` | 1 to 200 (profile links) | 20 |
| `replies:` | include replies (profile links) | `false` |
| `reposts:` | include reposts (profile links) | `false` |
| `paper:` | `:a4`, `:letter` (PDF) | `:a4` |

A `TwitterViewer::Document` has `body`, `content_type`, `filename` (PDF), `credits_charged`, `credits_remaining`, `rate_limit_remaining` and `posts_returned` (Markdown and text).

### Replies

```ruby
result = client.replies("https://x.com/jack/status/20", max: 50)
result.replies.each { |reply| puts reply.text }
```

### Credits

```ruby
balance = client.credits # costs no credits
puts balance.total, balance.plan.remaining, balance.purchased.remaining
```

### Domain swap

The same conversion addressed like an x.com URL. Returns a Markdown `Document` unless `format:` says otherwise.

```ruby
markdown = client.swap_profile("NASA", max: 10).body
text = client.swap_post("jack", "20", format: :text).body
data = client.swap_post("jack", "20", format: :json).to_convert_result
```

## Errors and retries

Every error raised for a request inherits from `TwitterViewer::Error`.

| Class | When |
| --- | --- |
| `APIError` | Non-2xx answer. Has `status`, `code`, `retry_after_sec`, `details` (string keys). |
| `ConnectionError` | No response (DNS, connection, TLS). |
| `TimeoutError` | A `ConnectionError`: the attempt ran out of time. |
| `UnexpectedResponseError` | A 2xx body that cannot be read, usually a wrong base URL. |

Values that can never work raise `ArgumentError`, and nothing is sent.

```ruby
begin
  client.replies("https://x.com/jack/status/20")
rescue TwitterViewer::APIError => e
  raise unless e.code == TwitterViewer::ErrorCode::LIMIT_REACHED

  puts e.details["reason"] # PLUS_REQUIRED or INSUFFICIENT_CREDITS
end
```

Every method is retried the same way, up to `max_retries` times:

- **429 and 5xx**, with or without an API error body (gateway error pages included).
- **Network errors**: failed connections, timeouts and dropped connections.

How retrying behaves:

- The wait is `retryAfterSec` when the server sends it, otherwise exponential backoff (about 0.5 s, 1 s, 2 s, at most 8 s).
- While an identical request is still running, the API waits for it; after a minute it answers 503 with `details.reason` = `IN_PROGRESS` and `retryAfterSec`, which is retried like any other 503.
- 402, other 4xx answers and 501 (`UNSUPPORTED`) are never retried.
- A wait longer than 120 seconds is not performed; the error is raised with `retry_after_sec` set.

Retrying does not cost credits twice: see [Credits](#credits).

## Credits

**1 credit = 1 post returned.** A quoted post counts as one more post; author profiles are free. Errors and empty results are free.

A repeated request by the same account within 10 minutes returns the first result and is not charged again, so retrying is safe. The same request means:

- convert and swap: the same link (case-insensitive) with the same scope, `max`, `replies` and `reposts`. Format and stats do not matter; PDF is tracked separately.
- replies: the same post id and `max`.

If that result was partial (limited by the balance, or a free website preview of a conversion) and the account now has credits, the request is treated as new and charged. Every authenticated request, including `credits`, counts toward the per-minute rate limit. Full rules: <https://twitterviewer.ai/docs/api>.

## Development

```bash
bundle install
bundle exec rake # RuboCop and tests
gem build twitterviewer.gemspec
```

Integration tests are skipped unless both variables are set (they spend a few credits):

```bash
TWITTERVIEWER_BASE_URL=http://localhost:3400 TWITTERVIEWER_API_KEY=tv_live_... bundle exec rake test
```

`openapi.json` is the contract; a test fails when an operation has no method.

## License

MIT
