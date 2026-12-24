# frozen_string_literal: true

RSpec.describe PoliPage::DocumentDescriptor do
  let(:fields) do
    {
      document_id: "doc_abc123", organization_id: "org_xyz",
      project_id: "proj_42", project_slug: "billing",
      template_id: "tpl_invoice_v1", template_slug: "invoice",
      environment: "live", api_key_id: "key_live_abc",
      format: "A4", orientation: "portrait", locale: "en-US",
      page_count: 2, size_bytes: 38_421,
      sha256: "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad",
      created_at: "2026-04-30T19:45:22Z",
      metadata: {}, expires_at: "2026-04-30T20:00:22Z",
      presigned_pdf_url: "https://s3.example/presigned/x.pdf",
      _client: nil
    }
  end

  it "is a Data value object with the documented wire fields + a _client back-reference" do
    desc = described_class.new(**fields)
    expect(desc.document_id).to eq("doc_abc123")
    expect(desc.presigned_pdf_url).to eq("https://s3.example/presigned/x.pdf")
    expect(desc.page_count).to eq(2)
  end

  it "builds without sha256 (code written before 0.19) and reads it as nil" do
    desc = described_class.new(**fields.except(:sha256))
    expect(desc.sha256).to be_nil
    expect(desc.document_id).to eq("doc_abc123")
  end

  it "builds without delete_after and storage (code written before they existed) and reads them as nil" do
    expect(described_class.new(**fields)).to have_attributes(delete_after: nil, storage: nil)
  end

  it "is frozen" do
    expect(described_class.new(**fields)).to be_frozen
  end

  describe ".from_wire" do
    let(:wire) { fields.except(:_client, :sha256) }

    it "reads a null sha256" do
      expect(described_class.from_wire(wire.merge(sha256: nil), client: nil).sha256).to be_nil
    end

    it "reads a body with no sha256 key (an API older than 0.19) as a nil sha256" do
      expect(described_class.from_wire(wire, client: nil).sha256).to be_nil
    end

    it "reads the sha256 the API sends, placed after size_bytes" do
      descriptor = described_class.from_wire(wire.merge(sha256: "ab" * 32), client: nil)
      expect(descriptor.sha256).to eq("ab" * 32)
      members = described_class.members
      expect(members[members.index(:size_bytes) + 1]).to eq(:sha256)
    end

    it "reads delete_after and storage" do
      descriptor = described_class.from_wire(
        wire.merge(delete_after: "2026-12-27T10:00:00.000Z", storage: "ephemeral"), client: nil
      )
      expect(descriptor).to have_attributes(delete_after: "2026-12-27T10:00:00.000Z", storage: "ephemeral")
    end

    it "keeps any storage value as is, with a null or absent delete_after read as nil", :aggregate_failures do
      [
        [{ delete_after: nil, storage: "permanent" }, nil, "permanent"],
        [{ delete_after: nil, storage: "archive-eu" }, nil, "archive-eu"],
        [{}, nil, nil]
      ].each do |extra, delete_after, storage|
        descriptor = described_class.from_wire(wire.merge(extra), client: nil)
        expect(descriptor).to have_attributes(delete_after: delete_after, storage: storage)
      end
    end
  end

  describe "#diagnostics" do
    # A render response body, translated from the wire as the client does it.
    def read(extra)
      wire = PoliPage::Internal::Wire
      body = JSON.parse(DocumentDescriptorJSON.build(**extra))
      described_class.from_wire(wire.from_wire(body, wire::PAYLOAD_KEYS), client: nil).diagnostics
    end

    def diagnostic(kind, message, element_id: nil, path: nil)
      PoliPage::Diagnostic.new(kind: kind, message: message, element_id: element_id, path: path)
    end

    it "reads what the render response says, keeping the entry's known keys", :aggregate_failures do
      [
        [{ diagnostics: [] }, []],
        [{ diagnostics: [{ kind: "clipped", message: "clipped", elementId: "total" }] },
         [diagnostic("clipped", "clipped", element_id: "total")]],
        [{ diagnostics: [{ kind: "missing-asset", message: "not found", path: "img/logo.png" }] },
         [diagnostic("missing-asset", "not found", path: "img/logo.png")]],
        [{ diagnostics: [{ kind: "dropped-font", message: "dropped", path: "fonts/a.woff2" }] },
         [diagnostic("dropped-font", "dropped", path: "fonts/a.woff2")]],
        [{ diagnostics: [{ kind: "new-kind", message: "something", severity: "low" }] },
         [diagnostic("new-kind", "something")]],
        [{}, nil]
      ].each do |extra, expected|
        expect(read(extra)).to eq(expected)
      end
    end

    it "is nil on a descriptor built without it" do
      expect(described_class.new(**fields).diagnostics).to be_nil
    end

    it "is plain hashes in #to_h, so its JSON form keeps their fields", :aggregate_failures do
      entry = diagnostic("clipped", "clipped", element_id: "total")
      [
        [[entry], [{ kind: "clipped", message: "clipped", element_id: "total", path: nil }]],
        [[], []],
        [nil, nil]
      ].each do |diagnostics, expected|
        expect(described_class.new(**fields, diagnostics: diagnostics).to_h[:diagnostics]).to eq(expected)
      end
    end
  end

  it "has no version field" do
    expect(described_class.members).not_to include(:version)
  end

  it "keeps any environment name as a plain String" do
    expect(described_class.new(**fields, environment: "eu-prod").environment).to eq("eu-prod")
  end

  it "accepts nil for nullable wire fields (project_id, orientation, locale, ...)" do
    nullable = fields.merge(project_id: nil, orientation: nil, locale: nil)
    desc = described_class.new(**nullable)
    expect(desc.project_id).to be_nil
    expect(desc.orientation).to be_nil
    expect(desc.locale).to be_nil
  end

  it "hides _client from #to_h output" do
    client = instance_double(PoliPage::Client)
    desc = described_class.new(**fields, _client: client)
    expect(desc.to_h).not_to have_key(:_client)
    expect(desc.to_h[:document_id]).to eq("doc_abc123")
  end

  it "has a compact #inspect that does not dump the client" do
    client = instance_double(PoliPage::Client)
    desc = described_class.new(**fields, _client: client)
    expect(desc.inspect).to include("doc_abc123")
    expect(desc.inspect).not_to include("_client")
  end

  describe "#download_pdf" do
    it "delegates to the back-reference client to fetch the bytes" do
      client = instance_double(PoliPage::Client)
      desc = described_class.new(**fields, _client: client)
      allow(client).to receive(:fetch_bytes).with(desc.presigned_pdf_url).and_return("%PDF-1.4 stub")

      expect(desc.download_pdf).to eq("%PDF-1.4 stub")
    end

    it "raises InternalError when _client is missing (descriptor wasn't attached)" do
      desc = described_class.new(**fields)
      expect { desc.download_pdf }
        .to raise_error(PoliPage::InternalError, /missing client back-reference/)
    end
  end
end
