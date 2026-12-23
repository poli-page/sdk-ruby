# frozen_string_literal: true

# The `text/html` answer of both previews (`documents.preview` and
# `render.preview`, sdk-specification.md §6.4 and §7.3).
RSpec.describe PoliPage::Internal::PreviewResponse do
  def read(body, headers)
    response = PoliPage::Internal::Transport::Response.new(status: 200, headers: headers, body: body.b,
                                                           body_error: nil)
    described_class.read(response)
  end

  {
    "text/html; charset=ISO-8859-1" => "Facture n\xB0".b,
    "text/html" => "Facture n°".b,
    "text/html; charset=bogus" => "Facture n°".b,
    nil => "Facture n°".b
  }.each do |content_type, body|
    it "returns the HTML as UTF-8 for Content-Type #{content_type.inspect}" do
      html = read(body, { "content-type" => content_type }.compact)[:html]
      expect(html).to eq("Facture n°")
      expect(html.encoding).to eq(Encoding::UTF_8)
    end
  end

  { "3" => 3, nil => 0, "" => 0, "garbage" => 0, "-1" => 0 }.each do |header, page_count|
    it "reads page_count #{page_count} from X-Document-Page-Count #{header.inspect}" do
      expect(read("<html/>", { "x-document-page-count" => header }.compact)[:page_count]).to eq(page_count)
    end
  end
end
