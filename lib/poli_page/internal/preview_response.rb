# frozen_string_literal: true

require_relative "constants"

module PoliPage
  module Internal
    # @api private
    #
    # Reads the `text/html` answer of a preview (`documents.preview` and
    # `render.preview`): the HTML is the body and the page count is in the
    # `X-Document-Page-Count` response header.
    module PreviewResponse
      module_function

      # @param response [PoliPage::Internal::Transport::Response]
      # @return [Hash] `{ html:, page_count: }`; `page_count` is 0 when the header is missing or bad
      def read(response)
        header = response.headers[Constants::HEADER_DOCUMENT_PAGE_COUNT]
        { html: html_text(response), page_count: header.to_s.match?(/\A\d+\z/) ? header.to_i : 0 }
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
      private_class_method :html_text
    end
  end
end
