# frozen_string_literal: true

require "digest"
require "uri"

require_relative "models/document_descriptor"
require_relative "models/document_preview_result"
require_relative "models/document_proof"
require_relative "models/thumbnail"
require_relative "models/verify_result"

module PoliPage
  module Resources
    # `client.documents` namespace (port of
    # sdk-node/src/documents.ts).
    class Documents
      def initialize(client)
        @client = client
      end

      # GET /v1/documents/:id — returns a `DocumentDescriptor` with the
      # client back-reference attached so `#download_pdf` works.
      #
      # @param id [String] the document id (e.g. `"doc_abc123"`)
      # @return [PoliPage::DocumentDescriptor]
      # @raise  [PoliPage::NotFoundError] on 404
      # @raise  [PoliPage::GoneError]     on 410 `DOCUMENT_GONE` (deleted, or a sandbox document over 30 days old)
      #
      # @example Re-fetch a stored document and download its PDF
      #   doc = client.documents.get("doc_abc123")
      #   File.binwrite("invoice.pdf", doc.download_pdf)
      def get(id)
        parsed = @client.execute_get(path_for(id))
        PoliPage::DocumentDescriptor.from_wire(parsed, client: @client)
      end

      # GET /v1/documents/:id/preview — returns the stored paginated HTML
      # plus the page count carried by the `X-Document-Page-Count` response
      # header. The body is `text/html`, NOT a JSON envelope. No engine work
      # — this is a snapshot read of the stored document.
      #
      # @param id [String]
      # @return   [PoliPage::DocumentPreviewResult] `{ html:, page_count: }`
      #
      # @example
      #   stored = client.documents.preview("doc_abc123")
      #   File.write("preview.html", stored.html)
      #   puts "#{stored.page_count} pages"
      def preview(id)
        response = @client.execute_get_raw("#{path_for(id)}/preview")
        page_count_header = response.headers[Internal::Constants::HEADER_DOCUMENT_PAGE_COUNT]
        page_count = page_count_header.to_s.match?(/\A\d+\z/) ? page_count_header.to_i : 0
        PoliPage::DocumentPreviewResult.new(html: html_text(response), page_count: page_count)
      end

      # POST /v1/documents/:id/thumbnails — the API expects the options nested
      # under a `thumbnails` key, or an empty body `{}` when no option is set.
      # Every option is optional; an unset (nil) option is not sent and the
      # API default applies. The SDK does not check bounds: the API answers
      # `400 VALIDATION_ERROR`. The response envelope `{ thumbnails: [...] }`
      # is unwrapped here. Returns an Array of `PoliPage::Thumbnail`; each
      # carries base64-encoded image bytes in `data` (decode with
      # `Base64.decode64(thumb.data)`).
      #
      # @param id      [String]
      # @param options [Hash] Forwarded to the wire under `thumbnails:`.
      #   - `width:` [Integer] 50-2000 px; API default 400
      #   - `format:` ["jpeg" | "webp" | "png"]; API default "jpeg"
      #   - `quality:` [Integer] 1-100 (jpeg only)
      #   - `pages:` [Array<Integer>] 1-based page numbers; default all pages
      # @return [Array<PoliPage::Thumbnail>]
      # @raise  [PoliPage::ValidationError]       on 400 (option out of bounds)
      # @raise  [PoliPage::PermissionDeniedError] on 403 `THUMBNAILS_NOT_AVAILABLE` (Free tier)
      #
      # @example
      #   thumbs = client.documents.thumbnails("doc_abc123", width: 320, format: "png", pages: [1])
      #   File.binwrite("page1.png", Base64.decode64(thumbs.first.data))
      def thumbnails(id, **options)
        set = options.compact
        body = set.empty? ? {} : { thumbnails: set }
        parsed = @client.execute_post("#{path_for(id)}/thumbnails", body: body)
        # Fields this SDK does not know are ignored (sdk-specification.md §10).
        parsed[:thumbnails].map { |t| PoliPage::Thumbnail.new(**t.slice(*PoliPage::Thumbnail.members)) }
      end

      # DELETE /v1/documents/:id — returns nil on `204`. Idempotent: the API
      # answers `204` again for an already-deleted document.
      #
      # @param id [String]
      # @return   [nil]
      # @raise    [PoliPage::PermissionDeniedError] on 403 (e.g. `ENVIRONMENT_PROTECTED`)
      #
      # @example
      #   client.documents.delete("doc_abc123")
      def delete(id)
        @client.execute_delete(path_for(id))
        nil
      end

      # GET /v1/documents/:id/proof - the proof of the document's generation
      # and the same payload signed by Poli Page as a compact JWS (ES256).
      # Unlike the other documents methods it also answers for a deleted or
      # expired document (`proof.document.state`). The SDK does not verify
      # the signature and validates no value: `type`, `version` and `state`
      # come back as the API sent them. To verify the JWS offline, fetch
      # `/.well-known/jwks.json` and use a JOSE library.
      #
      # @param id [String] the document id
      # @return   [PoliPage::DocumentProofResult] `{ proof:, jws: }`
      # @raise    [PoliPage::NotFoundError] on 404 `PROOF_NOT_AVAILABLE` (no hash recorded) or `DOCUMENT_NOT_FOUND`
      # @raise    [PoliPage::APIError]      on 503 `PROOF_SIGNING_UNAVAILABLE` (retried like any 5xx)
      #
      # @example
      #   result = client.documents.proof("doc_abc123")
      #   puts result.proof.hashes.pdf_sha256
      def proof(id)
        PoliPage::DocumentProofResult.from_wire(@client.execute_get("#{path_for(id)}/proof"))
      end

      # POST /v1/integrity/verify - the documents of the key's organization,
      # environment and project scope whose PDF has this SHA-256, newest
      # first. No match is an empty list, never an error. The hash is sent as
      # given: a value that is not 64 lowercase hex characters gets the API's
      # `400 VALIDATION_ERROR`.
      #
      # @param sha256 [String] 64 lowercase hex characters
      # @return       [PoliPage::VerifyResult] `{ matches: }`
      # @raise        [PoliPage::ValidationError] on 400
      #
      # @example
      #   result = client.documents.verify("ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad")
      #   puts result.matches.map(&:document_id)
      def verify(sha256)
        parsed = @client.execute_post(Internal::Constants::PATH_INTEGRITY_VERIFY, body: { sha256: sha256 })
        PoliPage::VerifyResult.from_wire(parsed)
      end

      # Hashes `bytes` with SHA-256 here, then calls {#verify}. The bytes are
      # never uploaded; exactly the bytes of the String are hashed, whatever
      # its encoding.
      #
      # @param bytes [String] the PDF bytes
      # @return      [PoliPage::VerifyResult]
      #
      # @example
      #   result = client.documents.verify_bytes(File.binread("invoice.pdf"))
      def verify_bytes(bytes)
        verify(Digest::SHA256.hexdigest(bytes))
      end

      # Hashes the file at `path` with SHA-256, read in chunks and never
      # whole into memory, then calls {#verify}. The file is never uploaded.
      # Only a regular file is read (a link to one is followed): the check
      # comes before the file is opened, so a FIFO cannot block it.
      #
      # @param path [String, Pathname]
      # @return     [PoliPage::VerifyResult]
      # @raise      [PoliPage::FileReadError] `io_error` when the file cannot be read (missing, a directory or
      #   another file that is not a regular file, unreadable): message `Failed to read file: <reason>`, the Ruby
      #   error as `cause`, no status, never retried, no request sent
      #
      # @example
      #   result = client.documents.verify_file("invoice.pdf")
      #   puts result.matches.empty? ? "not issued by Poli Page" : "issued by Poli Page"
      def verify_file(path)
        verify(hash_file(path))
      end

      private

      # Bytes read at a time when hashing a file.
      HASH_CHUNK_BYTES = 65_536
      private_constant :HASH_CHUNK_BYTES

      # Errors of the file system: `Errno::*` and Ruby's own `IOError`.
      FILE_READ_ERRORS = [SystemCallError, ::IOError].freeze
      private_constant :FILE_READ_ERRORS

      # SHA-256 of the regular file at `path`, as lowercase hex. The file's
      # attributes are read first (`File.stat` follows links) and anything
      # but a regular file is refused before it is opened, as a FIFO would
      # block the open.
      def hash_file(path)
        digest = Digest::SHA256.new
        file_read do
          raise ::IOError, "#{path}: not a regular file" unless File.stat(path).file?

          File.open(path, "rb") do |io|
            chunk = +""
            digest << chunk while io.read(HASH_CHUNK_BYTES, chunk)
          end
        end
        digest.hexdigest
      end

      def file_read
        yield
      rescue *FILE_READ_ERRORS => e
        raise PoliPage::FileReadError.new(cause: e)
      end

      # Net::HTTP hands the body over as binary. Read it in the `charset` of
      # its `Content-Type` (UTF-8, what the API sends, when there is none or
      # it is unknown) and return it as UTF-8.
      def html_text(response)
        charset = response.headers["content-type"].to_s[/charset="?([^";\s]+)/i, 1]
        encoding = charset ? Encoding.find(charset) : Encoding::UTF_8
        response.body.to_s.dup.force_encoding(encoding).encode(Encoding::UTF_8, invalid: :replace, undef: :replace)
      rescue ArgumentError
        response.body.to_s.dup.force_encoding(Encoding::UTF_8)
      end

      # Ruby 3.2+ `URI.encode_uri_component` matches JS `encodeURIComponent`
      # (used by sdk-node). `CGI.escape` would form-encode spaces as `+`,
      # which the deployed API rejects in path segments.
      def path_for(id)
        "#{Internal::Constants::PATH_DOCUMENTS}/#{URI.encode_uri_component(id)}"
      end
    end
  end
end
