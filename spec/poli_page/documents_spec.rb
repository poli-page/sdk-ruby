# frozen_string_literal: true

# Ports sdk-node/tests/documents.test.ts. The Ruby SDK splits the namespace
# behind `client.documents`; methods accept positional `id` first (URL path
# fragment), followed by kwargs as needed.

require "fileutils"
require "tmpdir"
require "timeout"

RSpec.describe PoliPage::Resources::Documents do
  let(:client) { PoliPage::Client.new(api_key: "pp_sandbox_abc", max_retries: 0) }
  let(:descriptor_json) { DocumentDescriptorJSON.build }

  describe "#get" do
    it "GETs /v1/documents/:id and returns a DocumentDescriptor" do
      stub = stub_request(:get, "https://api.poli.page/v1/documents/doc_abc123")
             .to_return(status: 200, body: descriptor_json)

      desc = client.documents.get("doc_abc123")
      expect(desc).to be_a(PoliPage::DocumentDescriptor)
      expect(desc.document_id).to eq("doc_abc123")
      expect(stub).to have_been_requested
    end

    it "attaches the client back-reference so #download_pdf works" do
      stub_request(:get, "https://api.poli.page/v1/documents/doc_abc123").to_return(status: 200, body: descriptor_json)
      stub_request(:get, "https://s3.example/presigned/x.pdf").to_return(status: 200, body: "%PDF-1.4 stub")
      desc = client.documents.get("doc_abc123")
      expect(desc.download_pdf).to eq("%PDF-1.4 stub")
    end

    it "URL-encodes the document id" do
      stub = stub_request(:get, "https://api.poli.page/v1/documents/doc%20with%20space")
             .to_return(status: 200, body: descriptor_json)
      client.documents.get("doc with space")
      expect(stub).to have_been_requested
    end

    it "raises NotFoundError on 404" do
      stub_request(:get, "https://api.poli.page/v1/documents/missing")
        .to_return(status: 404, body: '{"code":"DOCUMENT_NOT_FOUND","message":"nope"}')
      expect { client.documents.get("missing") }.to raise_error(PoliPage::NotFoundError)
    end

    it "raises GoneError with code DOCUMENT_GONE on 410 (deleted or expired sandbox document)" do
      stub_request(:get, "https://api.poli.page/v1/documents/doc_old")
        .to_return(status: 410, body: '{"error":"DOCUMENT_GONE","detail":"gone"}')
      expect { client.documents.get("doc_old") }
        .to raise_error(PoliPage::GoneError) { |e| expect(e.code).to eq(PoliPage::ErrorCodes::DOCUMENT_GONE) }
    end

    it "decodes any environment name, e.g. staging" do
      stub_request(:get, "https://api.poli.page/v1/documents/doc_abc123")
        .to_return(status: 200, body: DocumentDescriptorJSON.build(environment: "staging"))
      expect(client.documents.get("doc_abc123").environment).to eq("staging")
    end

    it "defaults a missing metadata to {}" do
      body = JSON.generate(JSON.parse(descriptor_json).except("metadata"))
      stub_request(:get, "https://api.poli.page/v1/documents/doc_abc123").to_return(status: 200, body: body)
      expect(client.documents.get("doc_abc123").metadata).to eq({})
    end

    it "maps the wire's deleteAfter and storage to #delete_after and #storage" do
      body = DocumentDescriptorJSON.build(deleteAfter: "2026-12-27T10:00:00.000Z", storage: "ephemeral")
      stub_request(:get, "https://api.poli.page/v1/documents/doc_abc123").to_return(status: 200, body: body)
      expect(client.documents.get("doc_abc123"))
        .to have_attributes(delete_after: "2026-12-27T10:00:00.000Z", storage: "ephemeral")
    end

    it "ignores response fields it does not know (e.g. a legacy version)" do
      stub_request(:get, "https://api.poli.page/v1/documents/doc_abc123")
        .to_return(status: 200, body: DocumentDescriptorJSON.build(version: "1.0.0"))
      expect(client.documents.get("doc_abc123").to_h).not_to have_key(:version)
    end
  end

  describe "#preview" do
    it "returns the HTML as UTF-8, read in the charset of its Content-Type" do
      stub_request(:get, "https://api.poli.page/v1/documents/doc_abc/preview")
        .to_return({ status: 200, body: "Facture n\xB0 1".b,
                     headers: { "Content-Type" => "text/html; charset=ISO-8859-1" } },
                   { status: 200, body: "Facture n°".b, headers: { "Content-Type" => "text/html" } },
                   { status: 200, body: "Facture n°".b, headers: { "Content-Type" => "text/html; charset=bogus" } })
      htmls = Array.new(3) { client.documents.preview("doc_abc").html }
      expect(htmls).to eq(["Facture n° 1", "Facture n°", "Facture n°"])
      expect(htmls.map(&:encoding).uniq).to eq([Encoding::UTF_8])
    end

    it "GETs /v1/documents/:id/preview, returns html + page_count from X-Document-Page-Count" do
      stub_request(:get, "https://api.poli.page/v1/documents/doc_abc/preview")
        .to_return(status: 200, body: "<html><body>page</body></html>",
                   headers: { "Content-Type" => "text/html", "X-Document-Page-Count" => "3" })

      result = client.documents.preview("doc_abc")
      expect(result).to be_a(PoliPage::DocumentPreviewResult)
      expect(result.html).to eq("<html><body>page</body></html>")
      expect(result.page_count).to eq(3)
    end

    it "defaults page_count to 0 when X-Document-Page-Count is absent" do
      stub_request(:get, "https://api.poli.page/v1/documents/doc_abc/preview")
        .to_return(status: 200, body: "<html/>", headers: { "Content-Type" => "text/html" })
      result = client.documents.preview("doc_abc")
      expect(result.page_count).to eq(0)
    end

    it "defaults page_count to 0 for non-numeric X-Document-Page-Count" do
      stub_request(:get, "https://api.poli.page/v1/documents/doc_abc/preview")
        .to_return(status: 200, body: "<html/>",
                   headers: { "Content-Type" => "text/html", "X-Document-Page-Count" => "garbage" })
      result = client.documents.preview("doc_abc")
      expect(result.page_count).to eq(0)
    end

    it "URL-encodes the document id" do
      stub = stub_request(:get, "https://api.poli.page/v1/documents/doc%2Fwith%2Fslashes/preview")
             .to_return(status: 200, body: "<html/>",
                        headers: { "X-Document-Page-Count" => "1" })
      client.documents.preview("doc/with/slashes")
      expect(stub).to have_been_requested
    end
  end

  describe "#thumbnails" do
    let(:thumbs_response) do
      JSON.generate(
        thumbnails: [
          { page: 1, width: 320, height: 452, contentType: "image/png", data: "img1" },
          { page: 2, width: 320, height: 452, contentType: "image/png", data: "img2" }
        ]
      )
    end

    it "POSTs to /v1/documents/:id/thumbnails wrapping options under `thumbnails`" do
      stub = stub_request(:post, "https://api.poli.page/v1/documents/doc_abc/thumbnails")
             .with do |req|
               body = JSON.parse(req.body)
               body == { "thumbnails" => { "width" => 320, "format" => "png" } }
             end
             .to_return(status: 200, body: thumbs_response)

      thumbs = client.documents.thumbnails("doc_abc", width: 320, format: "png")
      expect(thumbs).to be_an(Array)
      expect(thumbs.size).to eq(2)
      expect(thumbs.first).to be_a(PoliPage::Thumbnail)
      expect(thumbs.first.page).to eq(1)
      expect(thumbs.first.content_type).to eq("image/png")
      expect(stub).to have_been_requested
    end

    it "URL-encodes the document id" do
      stub_request(:post, "https://api.poli.page/v1/documents/doc%20with%20space/thumbnails")
        .to_return(status: 200, body: thumbs_response)
      result = client.documents.thumbnails("doc with space", width: 320)
      expect(result).to be_an(Array)
    end

    it "sends {} when no option is given" do
      stub = stub_request(:post, "https://api.poli.page/v1/documents/doc_abc/thumbnails")
             .with { |req| JSON.parse(req.body) == {} }
             .to_return(status: 200, body: thumbs_response)
      expect(client.documents.thumbnails("doc_abc").size).to eq(2)
      expect(stub).to have_been_requested
    end

    it "sends {} when every option is nil" do
      stub = stub_request(:post, "https://api.poli.page/v1/documents/doc_abc/thumbnails")
             .with { |req| JSON.parse(req.body) == {} }
             .to_return(status: 200, body: thumbs_response)
      client.documents.thumbnails("doc_abc", width: nil, format: nil)
      expect(stub).to have_been_requested
    end

    it "accepts webp and forwards every option without a client-side check" do
      stub = stub_request(:post, "https://api.poli.page/v1/documents/doc_abc/thumbnails")
             .with do |req|
               JSON.parse(req.body) == {
                 "thumbnails" => { "width" => 10, "format" => "webp", "quality" => 500, "pages" => [0] }
               }
             end
             .to_return(status: 200, body: thumbs_response)
      client.documents.thumbnails("doc_abc", width: 10, format: "webp", quality: 500, pages: [0])
      expect(stub).to have_been_requested
    end

    it "surfaces the API's 400 VALIDATION_ERROR for out-of-bounds options" do
      stub_request(:post, "https://api.poli.page/v1/documents/doc_abc/thumbnails")
        .to_return(status: 400, body: '{"error":"VALIDATION_ERROR","detail":"width must be >= 50"}')
      expect { client.documents.thumbnails("doc_abc", width: 10) }
        .to raise_error(PoliPage::ValidationError) { |e| expect(e.code).to eq("VALIDATION_ERROR") }
    end

    it "omits nil-valued knobs from the wire body" do
      stub = stub_request(:post, "https://api.poli.page/v1/documents/doc_abc/thumbnails")
             .with do |req|
               body = JSON.parse(req.body)
               body["thumbnails"] == { "width" => 320 }
             end
             .to_return(status: 200, body: thumbs_response)
      client.documents.thumbnails("doc_abc", width: 320)
      expect(stub).to have_been_requested
    end
  end

  describe "#delete" do
    it "DELETEs /v1/documents/:id and returns nil" do
      stub = stub_request(:delete, "https://api.poli.page/v1/documents/doc_abc")
             .to_return(status: 204, body: "")
      expect(client.documents.delete("doc_abc")).to be_nil
      expect(stub).to have_been_requested
    end

    it "URL-encodes the document id" do
      stub = stub_request(:delete, "https://api.poli.page/v1/documents/doc%20with%20space")
             .to_return(status: 204, body: "")
      client.documents.delete("doc with space")
      expect(stub).to have_been_requested
    end

    it "is idempotent: re-deleting an already-deleted document resolves on 204" do
      stub = stub_request(:delete, "https://api.poli.page/v1/documents/doc_abc")
             .to_return(status: 204, body: "")
      expect(client.documents.delete("doc_abc")).to be_nil
      expect(client.documents.delete("doc_abc")).to be_nil
      expect(stub).to have_been_requested.twice
    end
  end

  describe "document integrity" do
    def verify_url = "https://api.poli.page/v1/integrity/verify"
    def abc_sha256 = "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad"
    def empty_sha256 = "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855"

    def matches_json
      JSON.generate(matches: [{ documentId: "doc_abc", projectSlug: "billing", templateSlug: nil,
                                environment: "sandbox", createdAt: "2026-12-04T09:00:00Z",
                                state: "deleted", extra: 1 }])
    end

    def stub_verify(hash)
      stub_request(:post, verify_url).with { |req| JSON.parse(req.body) == { "sha256" => hash } }
                                     .to_return(status: 200, body: matches_json)
    end

    describe "#proof" do
      def proof_json
        JSON.generate(
          jws: "a.b.c",
          proof: { iss: "https://api.poli.page", iat: 1_796_380_000, type: "poli-page.document-proof",
                   version: 2, seal: { day: "2026-12-04" }, engineVersion: nil,
                   document: { id: "doc_abc", organizationId: "org_1", projectId: nil, projectSlug: nil,
                               templateSlug: nil, environment: "staging", createdAt: "2026-12-04T09:00:00Z",
                               pageCount: 2, sizeBytes: 10, format: "A4", state: "sealed", extra: true },
                   hashes: { pdfSha256: abc_sha256, dataSha256: nil, bundleHash: nil } }
        )
      end

      it "GETs /v1/documents/:id/proof without an Idempotency-Key and returns a DocumentProofResult" do
        stub = stub_request(:get, "https://api.poli.page/v1/documents/doc%20abc/proof")
               .with { |req| !req.headers.key?("Idempotency-Key") }
               .to_return(status: 200, body: proof_json)
        result = client.documents.proof("doc abc")
        expect(result).to be_a(PoliPage::DocumentProofResult)
        expect(result.jws).to eq("a.b.c")
        expect(result.proof).to be_a(PoliPage::DocumentProof)
        expect(result.proof.document).to be_a(PoliPage::DocumentProofDocument)
        expect(result.proof.hashes).to be_a(PoliPage::DocumentProofHashes)
        expect(stub).to have_been_requested
      end

      it "returns an unknown state, type, version and environment unchanged and drops unknown fields" do
        stub_request(:get, "https://api.poli.page/v1/documents/doc_abc/proof")
          .to_return(status: 200, body: proof_json)
        proof = client.documents.proof("doc_abc").proof
        expect([proof.version, proof.document.state, proof.document.environment]).to eq([2, "sealed", "staging"])
        expect(proof.to_h.keys).to eq(PoliPage::DocumentProof.members)
        expect(proof.document.to_h.keys).to eq(PoliPage::DocumentProofDocument.members)
        expect(proof.engine_version).to be_nil
        expect(proof.hashes.pdf_sha256).to eq(abc_sha256)
      end

      it "raises invalid_response on a 200 whose body is not JSON" do
        stub_request(:get, "https://api.poli.page/v1/documents/doc_abc/proof")
          .to_return(status: 200, body: "not json")
        expect { client.documents.proof("doc_abc") }
          .to raise_error(PoliPage::InvalidResponseError) { |e|
            expect([e.code, e.retryable?]).to eq(["invalid_response", false])
          }
      end
    end

    describe "#verify" do
      it "POSTs the hash as given and returns a VerifyResult of IntegrityMatch" do
        stub = stub_verify("ABC")
        result = client.documents.verify("ABC")
        expect(result).to be_a(PoliPage::VerifyResult)
        match = result.matches.first
        expect(match).to be_a(PoliPage::IntegrityMatch)
        expect([match.document_id, match.template_slug, match.state]).to eq(["doc_abc", nil, "deleted"])
        expect(match.to_h.keys).to eq(PoliPage::IntegrityMatch.members)
        expect(stub).to have_been_requested
      end

      it "raises invalid_response on a 200 whose body is not JSON" do
        stub_request(:post, verify_url).to_return(status: 200, body: "not json")
        expect { client.documents.verify(abc_sha256) }
          .to raise_error(PoliPage::InvalidResponseError) { |e|
            expect([e.code, e.retryable?]).to eq(["invalid_response", false])
          }
      end

      it "sends an Idempotency-Key" do
        stub = stub_request(:post, verify_url)
               .with { |req| req.headers["Idempotency-Key"].to_s.match?(/\A[0-9a-f-]{36}\z/) }
               .to_return(status: 200, body: '{"matches":[]}')
        expect(client.documents.verify(abc_sha256).matches).to eq([])
        expect(stub).to have_been_requested
      end
    end

    describe "#verify_bytes" do
      it "sends the SHA-256 of the bytes" do
        stub = stub_verify(abc_sha256)
        expect(client.documents.verify_bytes("abc").matches.size).to eq(1)
        expect(stub).to have_been_requested
      end

      it "sends the SHA-256 of zero bytes" do
        stub = stub_verify(empty_sha256)
        client.documents.verify_bytes("")
        expect(stub).to have_been_requested
      end

      it "hashes exactly the slice it is given" do
        stub = stub_verify(abc_sha256)
        client.documents.verify_bytes("xxabcyy".byteslice(2, 3))
        expect(stub).to have_been_requested
      end
    end

    describe "#verify_file" do
      let(:dir) { Dir.mktmpdir("poli-page-verify") }

      after { FileUtils.remove_entry(dir) }

      def read_failure(path)
        client.documents.verify_file(path)
        nil
      rescue PoliPage::FileReadError => e
        e
      end

      def expect_read_failure(path)
        stub = stub_request(:post, verify_url)
        error = read_failure(path)
        expect(error).to be_a(PoliPage::FileReadError)
        expect_io_error(error)
        expect(stub).not_to have_been_requested
        error
      end

      def expect_io_error(error)
        expect([error.code, error.status, error.request_id, error.retryable?]).to eq(["io_error", nil, nil, false])
        expect(error.message).to start_with("Failed to read file: ")
      end

      it "sends the SHA-256 of the file, from a String or a Pathname path" do
        path = File.join(dir, "abc.pdf")
        File.binwrite(path, "abc")
        stub = stub_verify(abc_sha256)
        expect(client.documents.verify_file(path).matches.size).to eq(1)
        expect(client.documents.verify_file(Pathname(path)).matches.size).to eq(1)
        expect(stub).to have_been_requested.twice
      end

      it "reads a file larger than one chunk" do
        path = File.join(dir, "big.bin")
        File.binwrite(path, "a" * 300_000)
        stub = stub_verify(Digest::SHA256.hexdigest("a" * 300_000))
        client.documents.verify_file(path)
        expect(stub).to have_been_requested
      end

      it "raises io_error for a file that does not exist, with the OS error as cause, and sends no request" do
        expect(expect_read_failure(File.join(dir, "missing.pdf")).cause).to be_a(Errno::ENOENT)
      end

      it "raises io_error for a directory, and sends no request" do
        stub = stub_request(:post, verify_url)
        expect { client.documents.verify_file(dir) }
          .to raise_error(PoliPage::FileReadError, "Failed to read file: #{dir}: not a regular file")
        expect(stub).not_to have_been_requested
      end

      it "raises io_error for a FIFO without blocking, and sends no request", skip: Gem.win_platform? do
        fifo = File.join(dir, "pipe")
        File.mkfifo(fifo)
        error = Timeout.timeout(5) { expect_read_failure(fifo) }
        expect(error.message).to eq("Failed to read file: #{fifo}: not a regular file")
      end

      it "raises io_error for an unreadable file", skip: Gem.win_platform? || Process.uid.zero? do
        path = File.join(dir, "locked.pdf")
        File.binwrite(path, "abc")
        File.chmod(0o000, path)
        expect(expect_read_failure(path).cause).to be_a(Errno::EACCES)
      end
    end
  end
end
