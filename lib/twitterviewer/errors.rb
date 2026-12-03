# frozen_string_literal: true

module TwitterViewer
  # Base class of every error raised by this library. Invalid arguments raise ArgumentError instead.
  class Error < StandardError; end

  # Every error code the service defines. Compare against APIError#code.
  module ErrorCode
    ALL = [
      INVALID_INPUT = "INVALID_INPUT",
      UNAUTHORIZED = "UNAUTHORIZED",
      FORBIDDEN = "FORBIDDEN",
      NOT_FOUND = "NOT_FOUND",
      PROTECTED = "PROTECTED",
      SUSPENDED = "SUSPENDED",
      CONFLICT = "CONFLICT",
      LIMIT_REACHED = "LIMIT_REACHED",
      RATE_LIMITED = "RATE_LIMITED",
      UPSTREAM = "UPSTREAM",
      UNSUPPORTED = "UNSUPPORTED",
      INTERNAL = "INTERNAL",
      TURNSTILE_FAILED = "TURNSTILE_FAILED",
      HUMAN_CHECK_REQUIRED = "HUMAN_CHECK_REQUIRED",
      INVALID_OR_EXPIRED_TOKEN = "INVALID_OR_EXPIRED_TOKEN",
      EMAIL_SEND_FAILED = "EMAIL_SEND_FAILED",
      EMAIL_NOT_CONFIGURED = "EMAIL_NOT_CONFIGURED",
      EMAIL_BLOCKED = "EMAIL_BLOCKED",
      SERVICE_UNAVAILABLE = "SERVICE_UNAVAILABLE"
    ].freeze
  end

  # The API answered with a non-2xx status.
  class APIError < Error
    # HTTP status.
    attr_reader :status
    # One of the ErrorCode values; nil when the body is not an API error (for example a gateway error page).
    attr_reader :code
    # Seconds to wait before trying again, when the server says so.
    attr_reader :retry_after_sec
    # Extra data with string keys, such as "reason", "required" and "balance" on a 402.
    attr_reader :details

    def initialize(message, status:, code: nil, retry_after_sec: nil, details: {})
      super(message)
      @status = status
      @code = code
      @retry_after_sec = retry_after_sec
      @details = details
    end
  end

  # No response was received: DNS, connection or TLS failure. The original exception is available as #cause.
  class ConnectionError < Error; end

  # The request ran longer than the client's timeout.
  class TimeoutError < ConnectionError; end

  # A successful status came with a body this library cannot read, which usually means the base URL is wrong.
  class UnexpectedResponseError < Error; end
end
