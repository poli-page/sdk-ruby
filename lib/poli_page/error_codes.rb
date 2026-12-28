# frozen_string_literal: true

module PoliPage
  # The API's known codes, with the HTTP status the API answers each with, then
  # the SDK's own. The list is not a closed set: `Error#code` is whatever string
  # the API returns (`unknown_error` when its body has none), and new codes
  # appear without an SDK release.
  #
  # The census (surface.map) reads this file and compares its string constants
  # with the API contract: every one of them is an error code.
  module ErrorCodes
    MISSING_API_KEY                 = "MISSING_API_KEY"                 # 401
    INVALID_API_KEY                 = "INVALID_API_KEY"                 # 401
    API_KEY_EXPIRED                 = "API_KEY_EXPIRED"                 # 401
    ACCOUNT_DELETION_SCHEDULED      = "ACCOUNT_DELETION_SCHEDULED"      # 401
    ORGANIZATION_DELETION_SCHEDULED = "ORGANIZATION_DELETION_SCHEDULED" # 401
    ORGANIZATION_PAYMENT_GRACE      = "ORGANIZATION_PAYMENT_GRACE"      # 403
    ORGANIZATION_CANCELLED          = "ORGANIZATION_CANCELLED"          # 403
    FORBIDDEN                       = "FORBIDDEN"                       # 403
    PROJECT_OUT_OF_SCOPE            = "PROJECT_OUT_OF_SCOPE"            # 403
    PROJECT_ROLE_REQUIRED           = "PROJECT_ROLE_REQUIRED"           # 403
    PROJECT_ACCESS_REQUIRES_PRO     = "PROJECT_ACCESS_REQUIRES_PRO"     # 403
    ENVIRONMENT_PROTECTED           = "ENVIRONMENT_PROTECTED"           # 403
    THUMBNAILS_NOT_AVAILABLE        = "THUMBNAILS_NOT_AVAILABLE"        # 403
    VALIDATION_ERROR                = "VALIDATION_ERROR"                # 400
    MISSING_DATA                    = "MISSING_DATA"                    # 400
    MISSING_TEMPLATE_SLUG           = "MISSING_TEMPLATE_SLUG"           # 400
    PROJECT_REQUIRED_FOR_DOCUMENT   = "PROJECT_REQUIRED_FOR_DOCUMENT"   # 400
    TEMPLATE_ERROR                  = "TEMPLATE_ERROR"                  # 400
    TEMPLATE_UNSAFE                 = "TEMPLATE_UNSAFE"                 # 400
    EMPTY_DOCUMENT                  = "EMPTY_DOCUMENT"                  # 400
    ENVIRONMENT_MISMATCH            = "ENVIRONMENT_MISMATCH"            # 400
    NOT_FOUND                       = "NOT_FOUND"                       # 404
    PROJECT_NOT_FOUND               = "PROJECT_NOT_FOUND"               # 404
    PROJECT_NOT_IN_ENVIRONMENT      = "PROJECT_NOT_IN_ENVIRONMENT"      # 404
    ENVIRONMENT_NOT_FOUND           = "ENVIRONMENT_NOT_FOUND"           # 404
    TEMPLATE_NOT_FOUND              = "TEMPLATE_NOT_FOUND"              # 404
    DOCUMENT_NOT_FOUND              = "DOCUMENT_NOT_FOUND"              # 404
    PROOF_NOT_AVAILABLE             = "PROOF_NOT_AVAILABLE"             # 404
    DOCUMENT_GONE                   = "DOCUMENT_GONE"                   # 410
    ORGANIZATION_PURGED             = "ORGANIZATION_PURGED"             # 410
    RENDER_BODY_TOO_LARGE           = "RENDER_BODY_TOO_LARGE"           # 413
    DOCUMENT_TOO_LARGE              = "DOCUMENT_TOO_LARGE"              # 413
    UNSUPPORTED_FEATURE             = "UNSUPPORTED_FEATURE"             # 422
    RATE_LIMIT_EXCEEDED             = "RATE_LIMIT_EXCEEDED"             # 429
    QUOTA_EXCEEDED                  = "QUOTA_EXCEEDED"                  # 429
    OVERAGE_CAP_EXCEEDED            = "OVERAGE_CAP_EXCEEDED"            # 429
    INTERNAL_ERROR                  = "INTERNAL_ERROR"                  # 500
    STORAGE_ERROR                   = "STORAGE_ERROR"                   # 500
    TEMPLATE_HTML_MISSING           = "TEMPLATE_HTML_MISSING"           # 500
    STORAGE_ACCESS_DENIED           = "STORAGE_ACCESS_DENIED"           # 502
    PUBLISH_IN_PROGRESS             = "PUBLISH_IN_PROGRESS"             # 503
    ORGANIZATION_MIGRATING          = "ORGANIZATION_MIGRATING"          # 503
    PROOF_SIGNING_UNAVAILABLE       = "PROOF_SIGNING_UNAVAILABLE"       # 503
    RENDER_TIMEOUT                  = "RENDER_TIMEOUT"                  # 504

    # Raised by the SDK itself, or by it for a failure outside the API.
    INVALID_OPTIONS  = "invalid_options"
    NETWORK_ERROR    = "network_error"
    TIMEOUT          = "timeout"
    DOWNLOAD_FAILED  = "DOWNLOAD_FAILED"
    INVALID_RESPONSE = "invalid_response"
    IO_ERROR         = "io_error"
  end
end
