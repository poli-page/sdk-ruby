# frozen_string_literal: true

# Integration test against the deployed develop API. Gated on:
#   - INTEGRATION=1
#   - POLI_PAGE_API_KEY=pp_sandbox_... (a sandbox key; any environment's key works)

return unless ENV["INTEGRATION"] == "1"

RSpec.describe "PoliPage::Client#documents.* (integration)" do
  before(:all) do
    skip "POLI_PAGE_API_KEY not set" unless ENV["POLI_PAGE_API_KEY"]
    WebMock.allow_net_connect!
  end

  after(:all) do
    WebMock.disable_net_connect!(allow_localhost: true)
  end

  let(:client) do
    opts = { api_key: ENV.fetch("POLI_PAGE_API_KEY") }
    opts[:base_url] = ENV["POLI_PAGE_TEST_BASE_URL"] if ENV["POLI_PAGE_TEST_BASE_URL"]
    PoliPage::Client.new(**opts)
  end

  let(:project)  { ENV.fetch("POLI_PAGE_TEST_PROJECT", "getting-started") }
  let(:template) { ENV.fetch("POLI_PAGE_TEST_TEMPLATE", "welcome") }

  let(:descriptor) do
    client.render.document(project: project, template: template, data: { name: "Ada" })
  end

  # Thumbnails are tier-gated on the API side: a Free-plan organization gets
  # THUMBNAILS_NOT_AVAILABLE. Skip the thumbnail assertions there, as the
  # other SDKs' integration suites do; any other error still fails.
  def thumbnails_or_skip(*args, **opts)
    client.documents.thumbnails(*args, **opts)
  rescue PoliPage::Error => e
    raise unless e.code == "THUMBNAILS_NOT_AVAILABLE"

    skip "thumbnails are not available on this organization's plan (#{e.code})"
  end

  it "documents.get round-trips a freshly rendered descriptor" do
    fetched = client.documents.get(descriptor.document_id)
    expect(fetched).to be_a(PoliPage::DocumentDescriptor)
    expect(fetched.document_id).to eq(descriptor.document_id)
    expect(fetched.page_count).to eq(descriptor.page_count)
  end

  it "documents.preview returns html + page_count" do
    result = client.documents.preview(descriptor.document_id)
    expect(result).to be_a(PoliPage::DocumentPreviewResult)
    expect(result.html).not_to be_empty
    expect(result.page_count).to be >= 1
  end

  it "documents.thumbnails works with no options (API defaults)" do
    thumbs = thumbnails_or_skip(descriptor.document_id)
    expect(thumbs).not_to be_empty
    expect(thumbs.first).to be_a(PoliPage::Thumbnail)
  end

  it "documents.thumbnails returns an array of Thumbnail" do
    thumbs = thumbnails_or_skip(descriptor.document_id, width: 320)
    expect(thumbs).to be_an(Array)
    expect(thumbs).not_to be_empty
    expect(thumbs.first).to be_a(PoliPage::Thumbnail)
    expect(thumbs.first.width).to eq(320)
    expect(thumbs.first.data).to be_a(String)
  end

  it "documents.proof returns the recorded hash of the render and a three-part JWS" do
    result = client.documents.proof(descriptor.document_id)
    expect(result).to be_a(PoliPage::DocumentProofResult)
    expect(result.proof.hashes.pdf_sha256).to eq(descriptor.sha256)
    expect(result.jws.split(".").size).to eq(3)
  end

  it "documents.verify_bytes finds the render by the hash of its PDF" do
    result = client.documents.verify_bytes(descriptor.download_pdf)
    expect(result.matches.map(&:document_id)).to include(descriptor.document_id)
  end

  it "documents.verify has no match for a hash that no PDF has" do
    expect(client.documents.verify("0" * 64).matches).to eq([])
  end

  it "documents.delete removes the document and is idempotent" do
    id = descriptor.document_id
    expect(client.documents.delete(id)).to be_nil
    expect(client.documents.delete(id)).to be_nil
    expect { client.documents.get(id) }
      .to raise_error(PoliPage::GoneError) { |e| expect(e.code).to eq("DOCUMENT_GONE") }
  end
end
