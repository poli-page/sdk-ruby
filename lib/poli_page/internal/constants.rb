# frozen_string_literal: true

require_relative "../error_codes"

module PoliPage
  module Internal
    # @api private
    #
    # Internal constants. Convention-private; do not depend on these from
    # outside the gem (no semver protection).
    module Constants
      # API paths (relative to the configured base URL).
      PATH_RENDER           = "/v1/render"
      PATH_PREVIEW          = "/v1/preview"
      PATH_ME               = "/v1/me"
      PATH_DOCUMENTS        = "/v1/documents"
      PATH_INTEGRITY_VERIFY = "/v1/integrity/verify"

      # Defaults (in seconds where applicable — Ruby's `Kernel#sleep`,
      # `Net::HTTP#open_timeout`, etc. all use seconds).
      DEFAULT_BASE_URL     = "https://api.poli.page"
      DEFAULT_MAX_RETRIES  = 2
      DEFAULT_RETRY_DELAY  = 0.5      # Node: 500 ms.
      DEFAULT_TIMEOUT      = 60       # Node: 60_000 ms.
      RETRY_AFTER_CAP      = 30       # Node: 30_000 ms.

      # API codes the SDK never retries, whatever the status or `Retry-After`
      # (sdk-specification.md §9.1): they last until the monthly reset or until
      # the bucket access is restored.
      NON_RETRYABLE_CODES = [
        ErrorCodes::QUOTA_EXCEEDED, ErrorCodes::OVERAGE_CAP_EXCEEDED, ErrorCodes::STORAGE_ACCESS_DENIED
      ].freeze

      # SDK codes never retried and never `retryable?`: the presigned-URL
      # download, a 2xx whose body is not JSON (whatever answered it will
      # answer the same again) and a file that cannot be written or read.
      NEVER_RETRIED_SDK_CODES = [
        ErrorCodes::DOWNLOAD_FAILED, ErrorCodes::INVALID_RESPONSE, ErrorCodes::IO_ERROR
      ].freeze

      # SDK error messages: exact texts of sdk-specification.md §8.3, the same
      # in every SDK (the API contract's `policy.sdkErrors` compares them).
      MESSAGE_INVALID_OPTIONS         = "apiKey is required"
      MESSAGE_NETWORK_ERROR           = "Network request failed"
      MESSAGE_TIMEOUT                 = "Request timed out after %<timeout_ms>dms"
      MESSAGE_DOWNLOAD_FAILED         = "Failed to download PDF: HTTP %<status>d"
      MESSAGE_DOWNLOAD_FAILED_NETWORK = "Failed to download PDF: network error"
      MESSAGE_DOWNLOAD_FAILED_TIMEOUT = "Failed to download PDF: timeout"
      MESSAGE_INVALID_RESPONSE        = "Invalid response: HTTP %<status>d body is not JSON"
      MESSAGE_IO_ERROR                = "Failed to write PDF: %<reason>s"
      MESSAGE_IO_READ_ERROR           = "Failed to read file: %<reason>s"
      MESSAGE_PROJECT_REQUIRED        = "project is required"

      # Header names (lowercase form — Net::HTTP normalises to lowercase on
      # the way back; matches the Node `x-request-id` convention).
      HEADER_AUTHORIZATION   = "Authorization"
      HEADER_ACCEPT          = "Accept"
      HEADER_CONTENT_TYPE    = "Content-Type"
      HEADER_USER_AGENT      = "User-Agent"
      HEADER_IDEMPOTENCY_KEY = "Idempotency-Key"
      HEADER_REQUEST_ID      = "x-request-id"
      HEADER_RETRY_AFTER     = "retry-after"

      # Response header of both previews carrying the page count.
      HEADER_DOCUMENT_PAGE_COUNT = "x-document-page-count"
    end
  end
end
