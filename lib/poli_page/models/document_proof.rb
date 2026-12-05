# frozen_string_literal: true

module PoliPage
  # The document a proof is about (sdk-specification.md §7.7). `state` is an
  # open set (`available`, `deleted` or `expired` today): it comes back as
  # the API sent it, like `environment`.
  DocumentProofDocument = Data.define(
    :id,
    :organization_id,
    :project_id,        # nullable on the wire
    :project_slug,      # nullable
    :template_slug,     # nullable
    :environment,       # any environment name
    :created_at,        # ISO 8601 String, not parsed
    :page_count,
    :size_bytes,
    :format,
    :state              # open set; not validated
  )

  # The recorded hashes of a proof: lowercase hex SHA-256 strings. The
  # data and bundle hashes are nil when the API did not record them.
  DocumentProofHashes = Data.define(:pdf_sha256, :data_sha256, :bundle_hash)

  # The payload of a proof (sdk-specification.md §7.7). `type` and `version`
  # are returned as the API sent them, never validated: a later API may send
  # another `version`. A field this SDK does not know is dropped; the
  # `jws` of the {DocumentProofResult} still holds it.
  DocumentProof = Data.define(
    :iss,
    :iat,            # Integer, seconds since the epoch
    :type,           # String, `poli-page.document-proof` today
    :version,        # Integer, 1 today
    :document,       # DocumentProofDocument
    :hashes,         # DocumentProofHashes
    :engine_version  # nullable
  )

  # What `client.documents.proof` returns: the proof and the same payload
  # signed by Poli Page, as a compact JWS (ES256). The SDK does not verify
  # the signature: use a JOSE library with `GET /.well-known/jwks.json`.
  DocumentProofResult = Data.define(:proof, :jws)

  class << DocumentProofResult
    # Build a result from a parsed `GET /v1/documents/:id/proof` body. Fields
    # this SDK does not know are dropped, at every level; a nullable field
    # the API leaves out is nil.
    #
    # @api private
    # @param parsed [Hash{Symbol=>Object}] snake_case-symbol-keyed body
    # @return [PoliPage::DocumentProofResult]
    def from_wire(parsed)
      raw = parsed.fetch(:proof)
      proof = DocumentProof.new(
        **pick(DocumentProof, raw),
        document: DocumentProofDocument.new(**pick(DocumentProofDocument, raw.fetch(:document))),
        hashes: DocumentProofHashes.new(**pick(DocumentProofHashes, raw.fetch(:hashes)))
      )
      new(proof: proof, jws: parsed.fetch(:jws))
    end

    private

    # The members of `type` read from `hash`, the nested ones excluded
    # (the caller builds them), an absent one as nil.
    def pick(type, hash)
      (type.members - %i[document hashes]).to_h { |name| [name, hash[name]] }
    end
  end
end
