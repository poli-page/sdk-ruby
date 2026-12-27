# frozen_string_literal: true

require "yard"
require_relative "../scripts/extract-api/method_pages"

RSpec.describe MethodPages do
  it "shows the keywords of a documented splat in the signature" do
    YARD::Registry.clear
    YARD.parse(File.expand_path("../lib/poli_page/documents.rb", __dir__))
    thumbnails = YARD::Registry.at("PoliPage::Resources::Documents#thumbnails")

    expect(described_class.render_signature("client.documents.thumbnails", thumbnails))
      .to eq("client.documents.thumbnails(id, width: nil, format: nil, quality: nil, pages: nil)")
  end
end
