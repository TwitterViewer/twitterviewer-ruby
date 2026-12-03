# frozen_string_literal: true

module TwitterViewer
  # A raw response body (Markdown, plain text, PDF or JSON) with the metadata sent in the response headers.
  class Document
    # body::                 Text in UTF-8, or the binary PDF.
    # content_type::         Content type of the body.
    # filename::             Suggested file name in UTF-8, PDF only. Contains no path separators.
    # credits_charged::      Credits charged by this call.
    # credits_remaining::    Credits left.
    # rate_limit_remaining:: Requests left in this minute; nil for accounts without a limit.
    # posts_returned::       Posts in the document, quoted posts included; Markdown and text only.
    attr_reader :body, :content_type, :filename, :credits_charged, :credits_remaining, :rate_limit_remaining,
                :posts_returned

    def initialize(body:, content_type:, filename: nil, credits_charged: nil, credits_remaining: nil,
                   rate_limit_remaining: nil, posts_returned: nil)
      @body = body
      @content_type = content_type
      @filename = filename
      @credits_charged = credits_charged
      @credits_remaining = credits_remaining
      @rate_limit_remaining = rate_limit_remaining
      @posts_returned = posts_returned
      freeze
    end

    # Writes the body to +path+ in binary mode.
    def save(path)
      File.binwrite(path, body)
    end

    # Parses the body of a swap call made with <tt>format: :json</tt>.
    def to_convert_result
      ConvertResult.from_hash(JSON.parse(body))
    rescue JSON::ParserError
      raise UnexpectedResponseError, "The document is not JSON; request format: :json to get a conversion result"
    end

    def to_s
      body
    end
  end
end
