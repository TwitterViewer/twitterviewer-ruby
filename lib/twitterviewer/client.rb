# frozen_string_literal: true

module TwitterViewer
  # Client of the TwitterViewer API. Instances are safe to share between threads.
  #
  # The API needs a Plus plan: without it every call raises APIError with status 402, code LIMIT_REACHED and
  # details["reason"] PLUS_REQUIRED.
  #
  #   client = TwitterViewer::Client.new(api_key: "tv_live_...")
  #   client.convert("https://x.com/jack/status/20").markdown
  #
  # The convert and swap methods take these keyword options; whatever you leave out is not sent,
  # so the server default applies:
  #
  # scope::   :thread (default), :post or :conversation. Post links only.
  # stats::   :all (default), :root or :off. Engagement numbers in the rendered document.
  # max::     Profile links only: number of recent posts, 1 to 200 (default 20).
  # replies:: Profile links only: include the account's replies.
  # reposts:: Profile links only: include reposts.
  # paper::   :a4 (default) or :letter. PDF only.
  class Client
    DEFAULT_BASE_URL = "https://twitterviewer.ai"
    DEFAULT_TIMEOUT = 90
    DEFAULT_MAX_RETRIES = 2
    # A 429 or 5xx asking to wait longer than this is raised instead of retried.
    MAX_RETRY_AFTER_SEC = 120

    BASE_BACKOFF_SEC = 0.5
    MAX_BACKOFF_SEC = 8.0
    CONVERT_OPTIONS = %i[scope stats max replies reposts paper].freeze
    MEDIA_TYPES = {
      "markdown" => "text/markdown",
      "obsidian" => "text/markdown",
      "text" => "text/plain",
      "json" => "application/json",
      "pdf" => "application/pdf"
    }.freeze
    NETWORK_ERRORS = [
      SocketError, SystemCallError, IOError, OpenSSL::SSL::SSLError, Net::HTTPBadResponse, Net::ProtocolError
    ].freeze
    private_constant :BASE_BACKOFF_SEC, :MAX_BACKOFF_SEC, :CONVERT_OPTIONS, :MEDIA_TYPES, :NETWORK_ERRORS

    attr_reader :base_url, :timeout, :max_retries

    # api_key::     Defaults to the TWITTERVIEWER_API_KEY environment variable.
    # base_url::    Defaults to TWITTERVIEWER_BASE_URL, then https://twitterviewer.ai.
    # timeout::     Seconds allowed to connect, and for each read or write, per attempt.
    # max_retries:: Retries after a 429, 5xx (except 501) or network error. 0 disables them.
    # sleeper::     Called with the number of seconds to wait between retries.
    def initialize(api_key: nil, base_url: nil, timeout: DEFAULT_TIMEOUT, max_retries: DEFAULT_MAX_RETRIES,
                   sleeper: ->(seconds) { sleep(seconds) })
      @api_key = (api_key || ENV.fetch("TWITTERVIEWER_API_KEY", nil)).to_s.strip
      raise ArgumentError, "An API key is required: pass api_key: or set TWITTERVIEWER_API_KEY" if @api_key.empty?
      raise ArgumentError, "timeout must be greater than 0" unless timeout.positive?
      raise ArgumentError, "max_retries must be 0 or more" if max_retries.negative?

      base_url ||= ENV.fetch("TWITTERVIEWER_BASE_URL", nil)
      base_url = DEFAULT_BASE_URL if base_url.to_s.empty?
      @base_url = base_url.sub(%r{/+\z}, "")
      raise ArgumentError, "base_url must start with http:// or https://" unless URI.parse(@base_url).is_a?(URI::HTTP)

      @timeout = timeout
      @max_retries = max_retries
      @sleeper = sleeper
    end

    # Hides the API key.
    def inspect
      "#<#{self.class.name} base_url=#{base_url.inspect}>"
    end

    # Converts a post, thread or profile (POST /api/v1/convert) and returns a ConvertResult.
    # +format+ only changes the markdown field (:obsidian); use #convert_to_pdf for PDF.
    def convert(url, format: nil, **options)
      reject_pdf(format)
      ConvertResult.from_hash(parse_json(post_convert(url, format, "application/json", options)))
    end

    # The same conversion through GET /api/v1/convert.
    def convert_by_query(url, format: nil, **options)
      reject_pdf(format)
      params = { url: url, **convert_params(format, options) }
      ConvertResult.from_hash(parse_json(get("/api/v1/convert", params, "application/json")))
    end

    # Converts a link and returns only the document body as a Document.
    # +format+ is :markdown (default), :obsidian or :text.
    def convert_to_text(url, format: :markdown, **options)
      unless %w[markdown obsidian text].include?(format.to_s)
        raise ArgumentError, "convert_to_text accepts format :markdown, :obsidian or :text"
      end

      document(post_convert(url, format, "text/markdown", options), format)
    end

    # Converts a link to a PDF rendered by the server and returns a Document.
    def convert_to_pdf(url, **options)
      document(post_convert(url, :pdf, "application/pdf", options), :pdf)
    end

    # Reads the replies under a post. +max+ is 1 to 100 (default 20).
    def replies(url, max: nil)
      RepliesResult.from_hash(parse_json(get("/api/v1/replies", { url: url, max: max }, "application/json")))
    end

    # The CreditBalance. Costs no credits.
    def credits
      CreditBalance.from_hash(parse_json(get("/api/v1/credits", {}, "application/json")))
    end

    # Recent posts of a profile, addressed like on x.com. Returns a Document, Markdown unless +format+
    # is :obsidian, :text, :json or :pdf.
    def swap_profile(handle, format: :markdown, **options)
      swap("/api/v1/swap/#{path_handle(handle)}", format, options)
    end

    # A post or thread, addressed like on x.com. Same formats as #swap_profile.
    def swap_post(handle, post_id, format: :markdown, **options)
      post_id = post_id.to_s
      raise ArgumentError, "post_id must be the numeric id of a post" unless post_id.match?(/\A\d{1,25}\z/)

      swap("/api/v1/swap/#{path_handle(handle)}/status/#{post_id}", format, options)
    end

    private

    def swap(path, format, options)
      accept = MEDIA_TYPES.fetch(format.to_s) do
        raise ArgumentError, "format must be :markdown, :obsidian, :text, :json or :pdf"
      end
      document(get(path, convert_params(format, options), accept), format)
    end

    def reject_pdf(format)
      raise ArgumentError, "Use convert_to_pdf to get a PDF" if format.to_s == "pdf"
    end

    def convert_params(format, options)
      unknown = options.keys - CONVERT_OPTIONS
      raise ArgumentError, "unknown keyword: #{unknown.map(&:inspect).join(', ')}" unless unknown.empty?

      { format: format, **options }.compact.transform_values { |v| v.is_a?(Symbol) ? v.to_s : v }
    end

    def path_handle(handle)
      name = handle.to_s.delete_prefix("@")
      return name if name.match?(/\A[A-Za-z0-9_]{1,15}\z/)

      raise ArgumentError, "handle must be an X username: 1 to 15 letters, digits or underscores"
    end

    def get(path, params, accept)
      uri = URI.parse(@base_url + path)
      params = params.compact
      uri.query = URI.encode_www_form(params) unless params.empty?
      perform(uri, Net::HTTP::Get.new(uri), accept)
    end

    def post_convert(url, format, accept, options)
      uri = URI.parse("#{@base_url}/api/v1/convert")
      request = Net::HTTP::Post.new(uri)
      request["content-type"] = "application/json"
      request.body = JSON.generate({ url: url, **convert_params(format, options) })
      perform(uri, request, accept)
    end

    # Sends the request, retrying 429, 5xx (except 501) and network errors, and returns a 2xx response.
    # Repeating a request is safe: the API returns the first result again without charging it twice.
    def perform(uri, request, accept)
      request["authorization"] = "Bearer #{@api_key}"
      request["accept"] = accept
      request["user-agent"] = "twitterviewer-ruby/#{VERSION}"

      attempt = 0
      loop do
        begin
          response = transmit(uri, request)
        rescue Timeout::Error, *NETWORK_ERRORS => e
          raise network_error(e) if attempt >= max_retries

          wait = backoff(attempt)
        else
          return response if response.is_a?(Net::HTTPSuccess)

          error = api_error(response)
          raise error unless attempt < max_retries && retryable?(error)

          wait = error.retry_after_sec || backoff(attempt)
        end
        @sleeper.call(wait)
        attempt += 1
      end
    end

    def transmit(uri, request)
      Net::HTTP.start(uri.hostname, uri.port, use_ssl: uri.scheme == "https", open_timeout: timeout,
                                              read_timeout: timeout, write_timeout: timeout) do |http|
        # Retries are handled here, not by Net::HTTP.
        http.max_retries = 0
        http.request(request)
      end
    end

    def network_error(error)
      return TimeoutError.new("The request timed out: #{error.message}") if error.is_a?(Timeout::Error)

      ConnectionError.new("Could not reach the API: #{error.message}")
    end

    def retryable?(error)
      # 501 means no data source can serve the request, so asking again does not help.
      return false unless error.status == 429 || (error.status >= 500 && error.status != 501)

      (error.retry_after_sec || 0) <= MAX_RETRY_AFTER_SEC
    end

    # Exponential backoff with jitter: about 0.5 s, 1 s, 2 s, up to 8 s.
    def backoff(attempt)
      [BASE_BACKOFF_SEC * (2**attempt), MAX_BACKOFF_SEC].min * rand(0.75..1.0)
    end

    def api_error(response)
      status = response.code.to_i
      body = begin
        JSON.parse(response.body.to_s.dup.force_encoding(Encoding::UTF_8))
      rescue JSON::ParserError
        nil
      end
      error = body.is_a?(Hash) && body["error"].is_a?(Hash) ? body["error"] : {}
      retry_after = error["retryAfterSec"] || integer_header(response, "retry-after")
      APIError.new(
        error["message"] || "The API answered with HTTP #{status}",
        status: status,
        code: error["code"],
        retry_after_sec: retry_after,
        details: error["details"] || {}
      )
    end

    def parse_json(response)
      data = JSON.parse(response.body.to_s.dup.force_encoding(Encoding::UTF_8))
      return data if data.is_a?(Hash)

      raise UnexpectedResponseError, "Expected a JSON object from the API; check the base URL"
    rescue JSON::ParserError
      raise UnexpectedResponseError, "Expected a JSON object from the API; check the base URL"
    end

    def document(response, format)
      expected = MEDIA_TYPES.fetch(format.to_s)
      content_type = response["content-type"].to_s
      unless content_type.downcase.start_with?(expected)
        raise UnexpectedResponseError,
              "Expected #{expected} from the API, got #{content_type.inspect}; check the base URL"
      end

      body = response.body.to_s.dup
      body.force_encoding(expected == "application/pdf" ? Encoding::BINARY : Encoding::UTF_8)
      Document.new(
        body: body.freeze,
        content_type: content_type,
        filename: filename(response["content-disposition"].to_s),
        credits_charged: integer_header(response, "x-credits-charged"),
        credits_remaining: integer_header(response, "x-credits-remaining"),
        rate_limit_remaining: integer_header(response, "x-ratelimit-remaining"),
        posts_returned: integer_header(response, "x-posts-returned")
      )
    end

    # Prefers the UTF-8 name (RFC 5987 filename*) over the ASCII fallback. Never returns a path.
    def filename(disposition)
      encoded = disposition[/filename\*=UTF-8''([^;\s]+)/i, 1]
      name = encoded && URI.decode_www_form_component(encoded.gsub("+", "%2B"))
      name = disposition[/filename="([^"]*)"/i, 1] unless name&.valid_encoding?
      name&.gsub(%r{[/\\\0]}, "-")
    end

    def integer_header(response, name)
      value = response[name]
      value.to_i if value&.match?(/\A\d+\z/)
    end
  end
end
