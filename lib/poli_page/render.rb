# frozen_string_literal: true

require_relative "internal/preview_response"
require_relative "models/document_descriptor"
require_relative "models/preview_result"

module PoliPage
  module Resources
    # `client.render` namespace. Each method captures a back-reference to the
    # parent `PoliPage::Client` and delegates HTTP execution through it.
    class Render
      def initialize(client)
        @client = client
      end

      # POST /v1/render — render and store the document, returning a
      # `PoliPage::DocumentDescriptor` with the client back-reference attached
      # so that `#download_pdf` works. The API renders the project's copy
      # published in the API key's environment; the SDK never sends an
      # environment. The request body holds only the seven render fields
      # (`project`, `template`, `data`, `metadata`, `format`, `orientation`,
      # `locale`); unset optional fields are omitted.
      #
      # @param project         [String]      project slug
      # @param template        [String]      template slug inside the project
      # @param data            [Hash]        template data, sent with its keys as given (never renamed)
      # @param format          [String, nil] one of `PoliPage::PageFormat::FORMATS`; API default when nil.
      #                                      Sent as given: the API answers another value with `400`.
      # @param orientation     [String, nil] "portrait" or "landscape"; API default when nil. Sent as given.
      # @param locale          [String, nil] BCP 47 (e.g. "en-US")
      # @param metadata        [Hash, nil]   primitive-valued metadata, sent as is and echoed unchanged on the
      #                                      descriptor (String keys, as the API returns them)
      # @param idempotency_key [String, nil] caller-supplied UUID; auto-generated if nil
      # @return [PoliPage::DocumentDescriptor]
      # @raise  [PoliPage::InvalidOptionsError] `PROJECT_REQUIRED_FOR_DOCUMENT` when `project` is nil or empty
      # @raise  [PoliPage::ValidationError] on 400 (e.g. `VALIDATION_ERROR` for an unknown `format`)
      # @raise  [PoliPage::NotFoundError]   on 404 (e.g. `TEMPLATE_NOT_FOUND`, `PROJECT_NOT_IN_ENVIRONMENT`)
      #
      # @example
      #   doc = client.render.document(
      #     project:  "billing",
      #     template: "invoice",
      #     data:     { invoiceNumber: "INV-001" },
      #     metadata: { customerId: "cust_123" }   # echoed on the descriptor
      #   )
      #   db.invoices.update(id: "INV-001", document_id: doc.document_id)
      #   pdf = doc.download_pdf
      def document(project:, template:, data:, format: nil, orientation: nil,
                   locale: nil, metadata: nil, idempotency_key: nil)
        body = render_body(project: project, template: template, data: data, metadata: metadata,
                           format: format, orientation: orientation, locale: locale)
        parsed = @client.execute_post(Internal::Constants::PATH_RENDER,
                                      body: body, idempotency_key: idempotency_key)
        PoliPage::DocumentDescriptor.from_wire(parsed, client: @client)
      end

      # Two-hop: render the document, then fetch the presigned PDF URL and
      # return the raw bytes (binary-encoded String). The presigned fetch
      # is unauthenticated and NOT subject to the retry policy.
      #
      # @param (see #document)
      # @return [String] raw PDF bytes
      # @raise  [PoliPage::DownloadError] on second-hop failure
      #
      # @example
      #   pdf = client.render.pdf(
      #     project: "billing", template: "invoice",
      #     data:    { invoiceNumber: "INV-001" }
      #   )
      #   File.binwrite("invoice.pdf", pdf)
      def pdf(project:, template:, data:, format: nil, orientation: nil,
              locale: nil, metadata: nil, idempotency_key: nil)
        desc = document(project: project, template: template, data: data,
                        format: format, orientation: orientation,
                        locale: locale, metadata: metadata, idempotency_key: idempotency_key)
        desc.download_pdf
      end

      # Streaming form of `#pdf`. With a block, yields raw chunks (binary
      # bytes) as they arrive. Without a block, returns an `Enumerator` so
      # the caller can `.each`, `.first(n)`, pipe into `Enumerable` chains,
      # etc.
      #
      # @param (see #document)
      # @yieldparam chunk [String] raw bytes
      # @return           [Enumerator, nil]
      # @raise            [PoliPage::DownloadError]
      #
      # @example Block form — pipe straight to a file
      #   File.open("invoice.pdf", "wb") do |io|
      #     client.render.pdf_stream(
      #       project: "billing", template: "invoice", data: data
      #     ) { |chunk| io.write(chunk) }
      #   end
      #
      # @example Enumerator form
      #   enum = client.render.pdf_stream(
      #     project: "billing", template: "invoice", data: data
      #   )
      #   total = enum.sum(&:bytesize)
      def pdf_stream(project:, template:, data:, format: nil, orientation: nil,
                     locale: nil, metadata: nil, idempotency_key: nil, &block)
        unless block
          return Enumerator.new do |yielder|
            pdf_stream(project: project, template: template, data: data,
                       format: format, orientation: orientation,
                       locale: locale, metadata: metadata,
                       idempotency_key: idempotency_key) { |chunk| yielder << chunk }
          end
        end

        desc = document(project: project, template: template, data: data,
                        format: format, orientation: orientation,
                        locale: locale, metadata: metadata, idempotency_key: idempotency_key)
        @client.stream_bytes(desc.presigned_pdf_url, &block)
      end

      # POST /v1/preview - the preview HTML of the published template for this
      # input, e.g. for a live preview while a user types. Nothing is stored
      # and nothing is billed: no document, no quota. A `sandbox` key's
      # preview is watermarked like its renders. Takes the arguments of
      # `#document`; the API ignores `metadata`.
      #
      # @param (see #document)
      # @return [PoliPage::PreviewResult] `{ html:, page_count: }`
      # @raise  [PoliPage::InvalidOptionsError] `PROJECT_REQUIRED_FOR_DOCUMENT` when `project` is nil or empty
      # @raise  [PoliPage::ValidationError] on 400
      # @raise  [PoliPage::APIError]        on 413 `DOCUMENT_TOO_LARGE` (the preview HTML is over the API's limit)
      # @raise  [PoliPage::RateLimitError]  on 429 (previews have their own rate window)
      #
      # @example
      #   preview = client.render.preview(
      #     project: "billing", template: "invoice",
      #     data:    { invoiceNumber: "INV-001" }
      #   )
      #   File.write("preview.html", preview.html)
      def preview(project:, template:, data:, format: nil, orientation: nil,
                  locale: nil, metadata: nil, idempotency_key: nil)
        body = render_body(project: project, template: template, data: data, metadata: metadata,
                           format: format, orientation: orientation, locale: locale)
        response = @client.execute_post_raw(Internal::Constants::PATH_PREVIEW,
                                            body: body, idempotency_key: idempotency_key)
        PoliPage::PreviewResult.new(**Internal::PreviewResponse.read(response))
      end

      private

      # The body of a render or a preview: the render fields that are set.
      def render_body(**fields)
        require_project!(fields[:project])
        fields.compact
      end

      # Ruby cannot make `project` non-nil in its signature: a missing or
      # empty one raises before any request (sdk-specification.md §5.4).
      # Nothing else is checked client-side: the API answers a bad `format`,
      # `orientation` or `data` with `400 VALIDATION_ERROR`.
      def require_project!(project)
        return unless project.nil? || project.to_s.empty?

        raise PoliPage::InvalidOptionsError.new(Internal::Constants::MESSAGE_PROJECT_REQUIRED,
                                                code: ErrorCodes::PROJECT_REQUIRED_FOR_DOCUMENT)
      end
    end
  end
end
