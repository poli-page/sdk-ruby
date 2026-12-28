# frozen_string_literal: true

require "json"

# Build `reference/errors.mdx` — every error class plus every known API
# error code, mirroring the structure in `lib/poli_page/errors.rb` and
# `lib/poli_page/error_codes.rb`.
module ErrorsPage
  module_function

  SDK_INTERNAL = [
    { code: "PoliPage::InvalidOptionsError", when: "`invalid_options`: the constructor got no API key (`apiKey is required`). Also code PROJECT_REQUIRED_FOR_DOCUMENT (`project is required`) when `project:` is nil or empty. Raised before any HTTP call. Not retryable." },
    { code: "PoliPage::ConnectionError",     when: "`network_error`: DNS, TCP or TLS failure, or a connection dropped before the whole answer arrived (`Network request failed`). Retryable." },
    { code: "PoliPage::TimeoutError",        when: "`timeout`: an attempt did not complete within the configured `timeout:` (`Request timed out after <ms>ms`). Retryable." },
    { code: "PoliPage::DownloadError",       when: "`DOWNLOAD_FAILED`: the presigned-URL download failed (`Failed to download PDF: HTTP <status>`, `Failed to download PDF: network error`, or `Failed to download PDF: timeout` when it outlasted `timeout:`). Never retried, whatever the storage status." },
    { code: "PoliPage::InvalidResponseError", when: "`invalid_response`: a 2xx answer whose body is not JSON, usually from a proxy (`Invalid response: HTTP <status> body is not JSON`), with the real 2xx as `status`. Never retried; `to_payload` answers 502." },
    { code: "PoliPage::FileWriteError",      when: "`io_error`: `render_to_file` could not write the file (`Failed to write PDF: <reason>`), the Ruby error as `cause`. No status, never retried; the target file is left untouched." },
    { code: "PoliPage::FileReadError",       when: "`io_error`: `documents.verify_file` could not read the file (`Failed to read file: <reason>`): a path that does not exist, a directory or another file that is not a regular file, an unreadable file. The Ruby error is `cause`. No status, never retried, no request sent." },
    { code: "PoliPage::InternalError",       when: "Unexpected response shape from the API (a 2xx JSON value that is not an object)." }
  ].freeze

  API_BY_STATUS = [
    { code: "PoliPage::ValidationError",       when: "HTTP 400 — request body or parameters rejected by the API." },
    { code: "PoliPage::AuthenticationError",   when: "HTTP 401 — missing or invalid API key." },
    { code: "PoliPage::PermissionDeniedError", when: "HTTP 403 — key lacks permission for the requested resource." },
    { code: "PoliPage::NotFoundError",         when: "HTTP 404 — project/template slug or document id does not exist." },
    { code: "PoliPage::GoneError",             when: "HTTP 410 — document deleted, or a sandbox document over 30 days old." },
    { code: "PoliPage::RateLimitError",        when: "HTTP 429 — per-key rate limit (retryable) or monthly quota / overage cap reached (not retryable)." },
    { code: "PoliPage::APIError",              when: "Any other 4xx / 5xx the SDK does not map to a more specific class." }
  ].freeze

  # One description per API code of the census, which the build checks.
  API_AUTH = [
    { code: "MISSING_API_KEY",        when: "No API key in the request." },
    { code: "INVALID_API_KEY",        when: "The API key is malformed, revoked, or belongs to a deleted environment or a disabled or deleted service account." },
    { code: "API_KEY_EXPIRED",        when: "The API key's expiry has passed." },
    { code: "ACCOUNT_DELETION_SCHEDULED", when: "A personal key whose owner's account deletion is scheduled (401)." },
    { code: "ORGANIZATION_DELETION_SCHEDULED", when: "The organization is scheduled for deletion (401)." }
  ].freeze

  API_BILLING = [
    { code: "ORGANIZATION_PAYMENT_GRACE", when: "The organization is in payment grace: read-only, writes are refused." },
    { code: "ORGANIZATION_CANCELLED",     when: "The organization has been cancelled: read-only until purge." },
    { code: "ORGANIZATION_PURGED",        when: "The organization has been purged (410)." },
    { code: "ORGANIZATION_MIGRATING",     when: "The organization's storage is being migrated (503). Retryable." },
    { code: "FORBIDDEN",                  when: "Document of another organization, or of another environment than the key's." },
    { code: "PROJECT_OUT_OF_SCOPE",       when: "The key is restricted to other projects than the one rendered." },
    { code: "PROJECT_ROLE_REQUIRED",      when: "The principal's role on a restricted project is too low (the body names requiredRole)." },
    { code: "PROJECT_ACCESS_REQUIRES_PRO", when: "Project-level access needs the Pro plan or above." },
    { code: "ENVIRONMENT_PROTECTED",      when: "documents.delete in a protected environment without role owner or admin." },
    { code: "THUMBNAILS_NOT_AVAILABLE",   when: "documents.thumbnails on the Free tier." }
  ].freeze

  API_NOT_FOUND = [
    { code: "NOT_FOUND",                  when: "Generic not found, e.g. a removed route." },
    { code: "ENVIRONMENT_NOT_FOUND",      when: "The environment of the request does not exist." },
    { code: "PROJECT_NOT_FOUND",          when: "No project with this slug in the organization." },
    { code: "PROJECT_NOT_IN_ENVIRONMENT", when: "The project was never published in the key's environment, or was removed from it." },
    { code: "TEMPLATE_NOT_FOUND",         when: "The template is absent from the environment's published copy." },
    { code: "DOCUMENT_NOT_FOUND",         when: "No stored document matches the supplied id." },
    { code: "PROOF_NOT_AVAILABLE",        when: "documents.proof on a document with no recorded hash (404). Not retried." },
    { code: "DOCUMENT_GONE",              when: "Deleted document, or sandbox document older than 30 days (410)." }
  ].freeze

  API_VALIDATION = [
    { code: "VALIDATION_ERROR",              when: "Body failed validation: an unknown field, or thumbnail options out of bounds." },
    { code: "MISSING_DATA",                  when: "Request body lacks the required `data` field." },
    { code: "MISSING_TEMPLATE_SLUG",         when: "Template slug is missing." },
    { code: "PROJECT_REQUIRED_FOR_DOCUMENT", when: "render.document was called without `project:`." },
    { code: "TEMPLATE_ERROR",                when: "The engine rejected the template or its data." },
    { code: "TEMPLATE_UNSAFE",               when: "The template, a partial or an SVG asset holds an injection attempt; the message names it. Not retryable." },
    { code: "EMPTY_DOCUMENT",                when: "The render produced zero pages." },
    { code: "ENVIRONMENT_MISMATCH",          when: "A key caller named another environment. Cannot happen with this SDK." },
    { code: "RENDER_BODY_TOO_LARGE",         when: "Request body over 2 MB (413)." },
    { code: "DOCUMENT_TOO_LARGE",            when: "The document exceeds an engine cap (413)." },
    { code: "UNSUPPORTED_FEATURE",           when: "A render, a preview or thumbnails asked for a feature the API does not support (422). Not retryable." }
  ].freeze

  API_RATE = [
    { code: "RATE_LIMIT_EXCEEDED",   when: "Over 120 render requests per 60 s for this key. Retryable." },
    { code: "QUOTA_EXCEEDED",        when: "Monthly quota reached. Not retryable: it lasts until the monthly reset." },
    { code: "OVERAGE_CAP_EXCEEDED",  when: "Overage cap reached (paid tiers). Not retryable." }
  ].freeze

  API_SERVER = [
    { code: "INTERNAL_ERROR",        when: "Unexpected server error. Retryable." },
    { code: "STORAGE_ERROR",         when: "The API could not look up the organization's storage (500). Retryable." },
    { code: "TEMPLATE_HTML_MISSING", when: "A render or a preview found the template but not its stored HTML (500). Retryable." },
    { code: "STORAGE_ACCESS_DENIED", when: "The organization's bring-your-own bucket refuses access (502). Not retryable: it lasts until the bucket role is restored." },
    { code: "PUBLISH_IN_PROGRESS",   when: "The project is being published into this environment (503, with Retry-After). Retryable." },
    { code: "PROOF_SIGNING_UNAVAILABLE", when: "documents.proof could not sign the proof (503). Retryable." },
    { code: "RENDER_TIMEOUT",        when: "The engine's time budget expired (504). Retryable." }
  ].freeze

  API_CODES = [API_AUTH, API_BILLING, API_NOT_FOUND, API_VALIDATION, API_RATE, API_SERVER]
              .flatten.map { |row| row[:code] }.freeze

  # Fails on a code of the census with no description, and on a description of
  # an API code the census does not have.
  def check_codes(census)
    sdk_text = SDK_INTERNAL.map { |row| row[:when] }.join(" ")
    missing = census.api_codes - API_CODES
    missing += census.sdk_codes.reject { |code| sdk_text.match?(/\b#{code}\b/) }
    raise "extractor: errors page: no description of #{missing.join(', ')}" unless missing.empty?

    stale = API_CODES - census.api_codes
    raise "extractor: errors page: #{stale.join(', ')} is not in the census" unless stale.empty?
  end

  def build(census)
    check_codes(census)
    <<~MDX
      ---
      title: Errors
      description: Every error class raised by the SDK plus every known API error code.
      ---

      import ErrorTable from '@preset/components/ErrorTable.astro';

      Every failure raised by the SDK is an instance of `PoliPage::Error` (a `StandardError` subclass). Catch a specific subclass when you want narrow handling, or `rescue PoliPage::Error` to handle every SDK failure at once. The error's `#code` reader is the machine-readable string returned by the API.

      ## SDK-internal classes

      Raised before any HTTP call, or in response to a network-layer failure.

      <ErrorTable errors={#{JSON.generate(SDK_INTERNAL)}} />

      ## API error classes (by HTTP status)

      The transport classifies API responses into one of these subclasses based on HTTP status. The `#code` reader carries the machine-readable string from the response body.

      <ErrorTable errors={#{JSON.generate(API_BY_STATUS)}} />

      ## Authentication codes

      <ErrorTable errors={#{JSON.generate(API_AUTH)}} />

      ## Organization state and permission codes

      <ErrorTable errors={#{JSON.generate(API_BILLING)}} />

      ## Not-found codes

      <ErrorTable errors={#{JSON.generate(API_NOT_FOUND)}} />

      ## Validation codes

      <ErrorTable errors={#{JSON.generate(API_VALIDATION)}} />

      ## Rate and quota codes

      <ErrorTable errors={#{JSON.generate(API_RATE)}} />

      ## Server codes

      <ErrorTable errors={#{JSON.generate(API_SERVER)}} />
    MDX
  end
end
