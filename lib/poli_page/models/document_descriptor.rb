# frozen_string_literal: true

require_relative "../internal/wire"

module PoliPage
  # Something a render did without failing: a clipped element, a missing
  # asset, a dropped font (sdk-specification.md §7.1). `kind` is an open set:
  # an entry of a kind this SDK does not know is kept, its `kind` string as the
  # API sent it; a field that is not a member below is dropped.
  Diagnostic = Data.define(
    :kind,       # "clipped", "missing-asset", "dropped-font", "missing-character",
                 # "ignored-attribute", "ignored-style", ...
    :message,
    :element_id, # sent for "clipped"; nil when not sent
    :path        # sent for "missing-asset" and "dropped-font"; nil when not sent
  )

  # The stored-document descriptor returned by `client.render.document` and
  # the `client.documents.*` methods. Carries every wire field plus an
  # SDK-attached `_client` back-reference used by `#download_pdf`.
  #
  # The `_client` field is hidden from `#to_h` and `#inspect` so it doesn't
  # leak into logs or marshalled representations.
  DocumentDescriptor = Data.define(
    :document_id,
    :organization_id,
    :project_id,         # nullable on the wire
    :project_slug,       # nullable
    :template_id,        # nullable
    :template_slug,      # nullable
    :environment,        # any environment name ("sandbox", "live", "staging", ...)
    :api_key_id,         # nullable
    :format,
    :orientation,        # nullable
    :locale,             # nullable
    :page_count,
    :size_bytes,
    :sha256,             # nullable
    :created_at,         # ISO 8601 String — not parsed (no extra deps)
    :metadata,           # Hash with the API's String keys, exactly as stored; nil → {}
    :presigned_pdf_url,
    :expires_at,         # ISO 8601 String
    :delete_after,       # ISO 8601 String, nil when the document is never deleted; never compared with the clock
    :storage,            # "ephemeral", "permanent", ... (an open set: any value is kept as is)
    :diagnostics,        # Array of Diagnostic on a render response; nil when the body has none
    :_client             # SDK back-reference; not part of the wire shape
  ) do
    # `sha256`, `delete_after`, `storage` and `diagnostics` are optional so
    # code that builds a descriptor without them (written before they existed,
    # or reading an API that does not send them) keeps working: an absent one
    # reads as nil.
    def initialize(sha256: nil, delete_after: nil, storage: nil, diagnostics: nil, **rest)
      super
    end

    # Fetch the PDF bytes from `presigned_pdf_url`. The URL has a ~15-minute
    # TTL — if it expired, call `client.documents.get(document_id)` to
    # refresh and retry.
    #
    # @return [String] raw PDF bytes (binary-encoded)
    # @raise  [PoliPage::DownloadError] on non-2xx or network failure
    # @raise  [PoliPage::InternalError] if the descriptor lacks a client back-reference
    def download_pdf
      raise PoliPage::InternalError, "DocumentDescriptor missing client back-reference" if _client.nil?

      _client.fetch_bytes(presigned_pdf_url)
    end

    # Plain values all the way down, so the hash can be logged or stored as JSON.
    def to_h
      super.except(:_client).merge(diagnostics: diagnostics&.map(&:to_h))
    end

    def inspect
      "#<PoliPage::DocumentDescriptor document_id=#{document_id.inspect} ...>"
    end
  end

  class << DocumentDescriptor
    # Build a descriptor from a parsed `POST /v1/render` or
    # `GET /v1/documents/:id` body. Fields this SDK does not know are
    # ignored, so the API can add fields without breaking the strict
    # `Data.define` constructor.
    #
    # @api private
    # @param parsed [Hash{Symbol=>Object}] snake_case-symbol-keyed body
    # @param client [PoliPage::Client]
    # @return [PoliPage::DocumentDescriptor]
    def from_wire(parsed, client:)
      fields = parsed.slice(*members)
      fields[:sha256] = parsed[:sha256] # a body without the key (API older than 0.19) reads as nil
      fields[:metadata] ||= {}
      fields[:diagnostics] = fields[:diagnostics]&.map { |entry| Internal::Wire.build(Diagnostic, entry) }
      fields[:_client] = client
      new(**fields)
    end
  end
end
