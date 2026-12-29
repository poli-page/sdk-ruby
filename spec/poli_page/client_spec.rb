# frozen_string_literal: true

RSpec.describe PoliPage::Client do
  let(:api_key) { "pp_sandbox_abc" }

  describe ".new (constructor validation)" do
    it "requires an api_key" do
      expect { described_class.new(api_key: nil) }.to raise_error(PoliPage::InvalidOptionsError, "apiKey is required")
      expect { described_class.new(api_key: "") }.to raise_error(PoliPage::InvalidOptionsError, "apiKey is required")
    end

    it "applies defaults from Internal::Constants" do
      client = described_class.new(api_key: api_key)
      expect(client.base_url).to eq("https://api.poli.page")
      expect(client.max_retries).to eq(2)
      expect(client.retry_delay).to eq(0.5)
      expect(client.timeout).to eq(60)
    end

    it "accepts overrides for base_url / max_retries / retry_delay / timeout" do
      client = described_class.new(
        api_key: api_key,
        base_url: "https://api.example.com",
        max_retries: 5,
        retry_delay: 0.25,
        timeout: 30
      )
      expect(client.base_url).to eq("https://api.example.com")
      expect(client.max_retries).to eq(5)
      expect(client.retry_delay).to eq(0.25)
      expect(client.timeout).to eq(30)
    end

    it "exposes a `render` resource namespace" do
      client = described_class.new(api_key: api_key)
      expect(client.render).to be_a(PoliPage::Resources::Render)
    end
  end

  describe "#inspect and #to_s" do
    %i[inspect to_s].each do |method|
      it "leaves the API key out of ##{method}" do
        printed = described_class.new(api_key: api_key).public_send(method)
        expect(printed).to eq('#<PoliPage::Client base_url="https://api.poli.page" timeout=60 max_retries=2>')
      end
    end
  end

  describe "request execution" do
    subject(:client) { described_class.new(api_key: api_key, max_retries: 0) }

    it "sends Authorization, Content-Type, Accept, User-Agent, Idempotency-Key on POST" do
      stub = stub_request(:post, "https://api.poli.page/v1/render")
             .with(
               headers: {
                 "Authorization" => "Bearer #{api_key}",
                 "Content-Type"  => "application/json",
                 "Accept"        => "application/json",
                 "User-Agent"    => "poli-page-sdk-ruby/#{PoliPage::VERSION}"
               }
             ) { |req| req.headers.key?("Idempotency-Key") }
             .to_return(status: 200, body: DocumentDescriptorJSON.build)

      client.render.document(project: "p", template: "t", data: {})
      expect(stub).to have_been_requested
    end

    it "uses a caller-supplied idempotency_key when provided" do
      stub = stub_request(:post, "https://api.poli.page/v1/render")
             .with(headers: { "Idempotency-Key" => "caller-key-123" })
             .to_return(status: 200, body: DocumentDescriptorJSON.build)
      client.render.document(project: "p", template: "t", data: {}, idempotency_key: "caller-key-123")
      expect(stub).to have_been_requested
    end
  end

  describe "retry loop" do
    let(:body) { DocumentDescriptorJSON.build }

    before { allow(PoliPage::Internal::HTTP).to receive(:sleep_at_least) } # don't actually sleep in tests

    context "with max_retries: 2 (default)" do
      subject(:client) { described_class.new(api_key: api_key) }

      it "retries on 500 up to max_retries + 1 attempts then raises APIError" do
        stub = stub_request(:post, "https://api.poli.page/v1/render")
               .to_return(status: 500, body: '{"code":"INTERNAL_ERROR","message":"boom"}')
        expect { client.render.document(project: "p", template: "t", data: {}) }.to raise_error(PoliPage::APIError)
        expect(stub).to have_been_requested.times(3)
      end

      it "retries on 429 and honours Retry-After" do
        stub_request(:post, "https://api.poli.page/v1/render")
          .to_return({ status: 429, body: "{}", headers: { "Retry-After" => "1" } },
                     { status: 200, body: body })
        client.render.document(project: "p", template: "t", data: {})
        expect(PoliPage::Internal::HTTP).to have_received(:sleep_at_least).with(1) # used Retry-After as-is
      end

      it "retries 503 PUBLISH_IN_PROGRESS after its Retry-After, then surfaces that code" do
        stub = stub_request(:post, "https://api.poli.page/v1/render")
               .to_return(status: 503, headers: { "Retry-After" => "1" },
                          body: '{"error":"PUBLISH_IN_PROGRESS","detail":"publish running"}')
        expect { client.render.document(project: "p", template: "t", data: {}) }
          .to raise_error(PoliPage::APIError) { |e|
            expect(e.code).to eq(PoliPage::ErrorCodes::PUBLISH_IN_PROGRESS)
            expect(e.status).to eq(503)
            expect(e.message).to eq("publish running")
          }
        expect(stub).to have_been_requested.times(3)
        expect(PoliPage::Internal::HTTP).to have_received(:sleep_at_least).with(1).twice
      end

      it "retries on PoliPage::ConnectionError" do
        stub_request(:post, "https://api.poli.page/v1/render")
          .to_raise(SocketError.new("dns")).then
          .to_return(status: 200, body: body)
        expect { client.render.document(project: "p", template: "t", data: {}) }.not_to raise_error
      end

      it "does NOT retry on 400 (ValidationError)" do
        stub = stub_request(:post, "https://api.poli.page/v1/render")
               .to_return(status: 400, body: '{"code":"VALIDATION_ERROR","message":"bad"}')
        expect { client.render.document(project: "p", template: "t", data: {}) }.to raise_error(PoliPage::ValidationError)
        expect(stub).to have_been_requested.times(1)
      end

      it "does NOT retry on 401" do
        stub = stub_request(:post, "https://api.poli.page/v1/render")
               .to_return(status: 401, body: '{"code":"INVALID_API_KEY","message":"bad key"}')
        expect { client.render.document(project: "p", template: "t", data: {}) }.to raise_error(PoliPage::AuthenticationError)
        expect(stub).to have_been_requested.times(1)
      end

      it "does NOT retry on 401 API_KEY_EXPIRED, and keeps the code verbatim" do
        stub = stub_request(:post, "https://api.poli.page/v1/render")
               .to_return(status: 401, body: '{"code":"API_KEY_EXPIRED","message":"expired"}')
        expect { client.render.document(project: "p", template: "t", data: {}) }
          .to raise_error(PoliPage::AuthenticationError) { |e| expect(e.code).to eq("API_KEY_EXPIRED") }
        expect(stub).to have_been_requested.times(1)
      end

      it "does NOT retry on 403 PROJECT_OUT_OF_SCOPE, and keeps the code verbatim" do
        stub = stub_request(:post, "https://api.poli.page/v1/render")
               .to_return(status: 403, body: '{"code":"PROJECT_OUT_OF_SCOPE","message":"out of scope"}')
        expect { client.render.document(project: "p", template: "t", data: {}) }
          .to raise_error(PoliPage::PermissionDeniedError) { |e| expect(e.code).to eq("PROJECT_OUT_OF_SCOPE") }
        expect(stub).to have_been_requested.times(1)
      end

      %w[PROJECT_ROLE_REQUIRED PROJECT_ACCESS_REQUIRES_PRO].each do |code|
        it "does NOT retry on 403 #{code}, and keeps the code verbatim" do
          stub = stub_request(:post, "https://api.poli.page/v1/render")
                 .to_return(status: 403, body: %({"code":"#{code}","message":"denied"}))
          expect { client.render.document(project: "p", template: "t", data: {}) }
            .to raise_error(PoliPage::PermissionDeniedError) { |e| expect(e.code).to eq(code) }
          expect(stub).to have_been_requested.times(1)
        end
      end
    end

    context "with max_retries: 0 (retries disabled)" do
      subject(:client) { described_class.new(api_key: api_key, max_retries: 0) }

      it "makes exactly one attempt on 500" do
        stub = stub_request(:post, "https://api.poli.page/v1/render")
               .to_return(status: 500, body: "{}")
        expect { client.render.document(project: "p", template: "t", data: {}) }.to raise_error(PoliPage::APIError)
        expect(stub).to have_been_requested.times(1)
      end
    end
  end

  describe "hooks" do
    let(:body) { DocumentDescriptorJSON.build }

    it "fires on_retry before each retry sleep, carrying a RetryEvent" do
      events = []
      client = described_class.new(api_key: api_key, on_retry: ->(e) { events << e })
      allow(PoliPage::Internal::HTTP).to receive(:sleep_at_least)
      stub_request(:post, "https://api.poli.page/v1/render")
        .to_return({ status: 500, body: "{}" }, { status: 200, body: body })
      client.render.document(project: "p", template: "t", data: {})
      expect(events.size).to eq(1)
      expect(events.first).to be_a(PoliPage::RetryEvent)
      expect(events.first.attempt).to eq(2)
      expect(events.first.delay_ms).to be_a(Integer)
      expect(events.first.delay_ms).to be > 0
      expect(events.first.reason).to be_a(PoliPage::APIError)
    end

    it "fires on_error once at terminal failure" do
      errors = []
      client = described_class.new(api_key: api_key, max_retries: 0, on_error: ->(e) { errors << e })
      stub_request(:post, "https://api.poli.page/v1/render")
        .to_return(status: 400, body: '{"code":"VALIDATION_ERROR","message":"bad"}')
      expect { client.render.document(project: "p", template: "t", data: {}) }.to raise_error(PoliPage::ValidationError)
      expect(errors.size).to eq(1)
      expect(errors.first).to be_a(PoliPage::ValidationError)
    end

    it "swallows exceptions raised inside hooks (Node #fireHook parity)" do
      client = described_class.new(
        api_key: api_key, max_retries: 0,
        on_error: ->(_e) { raise "hook exploded" }
      )
      stub_request(:post, "https://api.poli.page/v1/render")
        .to_return(status: 400, body: '{"code":"VALIDATION_ERROR","message":"bad"}')
      expect { client.render.document(project: "p", template: "t", data: {}) }.to raise_error(PoliPage::ValidationError)
    end
  end

  describe "a 2xx whose body is not JSON" do
    let(:errors) { [] }
    let(:client) { described_class.new(api_key: api_key, max_retries: 2, on_error: ->(e) { errors << e }) }
    let(:request_id) { { "x-request-id" => "req_proxy" } }

    {
      "not JSON" => { status: 200, body: "<html>ok</html>" },
      "empty" => { status: 200, body: "" },
      "absent (204)" => { status: 204 }
    }.each do |label, answer|
      it "raises invalid_response through on_error, without retrying, when it is #{label}" do
        stub = stub_request(:get, "https://api.poli.page/v1/documents/doc_abc")
               .to_return(answer.merge(headers: request_id))
        expect { client.documents.get("doc_abc") }
          .to raise_error(PoliPage::InvalidResponseError,
                          "Invalid response: HTTP #{answer[:status]} body is not JSON") { |e|
            expect([e.code, e.status, e.request_id, e.retryable?])
              .to eq(["invalid_response", answer[:status], "req_proxy", false])
          }
        expect(errors.map(&:class)).to eq([PoliPage::InvalidResponseError])
        expect(stub).to have_been_requested.once
      end
    end

    {
      "render.document" => lambda { |c|
        c.render.document(project: "p", template: "t", data: {})
      },
      "render.pdf" => ->(c) { c.render.pdf(project: "p", template: "t", data: {}) },
      "render.pdf_stream" => ->(c) { c.render.pdf_stream(project: "p", template: "t", data: {}) { |_| nil } },
      "documents.thumbnails" => ->(c) { c.documents.thumbnails("doc_abc") }
    }.each do |method, call|
      it "raises invalid_response from #{method}" do
        stub_request(:post, %r{\Ahttps://api\.poli\.page/v1/}).to_return(status: 201, body: "<html>",
                                                                         headers: request_id)
        expect { call.call(client) }
          .to raise_error(PoliPage::InvalidResponseError) { |e| expect([e.status, e.request_id]).to eq([201, "req_proxy"]) }
      end
    end

    it "keeps the JSON parser's error as cause, and nil as request_id when the answer has none" do
      stub_request(:get, "https://api.poli.page/v1/documents/doc_abc").to_return(status: 200, body: "{")
      expect { client.documents.get("doc_abc") }
        .to raise_error(PoliPage::InvalidResponseError) { |e|
          expect(e.cause).to be_a(JSON::ParserError)
          expect(e.request_id).to be_nil
        }
    end

    it "raises INTERNAL_ERROR, without retrying, for JSON that is not an object" do
      stub = stub_request(:get, "https://api.poli.page/v1/documents/doc_abc").to_return(status: 200, body: "[]")
      expect { client.documents.get("doc_abc") }
        .to raise_error(PoliPage::InternalError, "response body was not a JSON object") { |e|
          expect([e.code, e.status, e.retryable?]).to eq(["INTERNAL_ERROR", 200, false])
        }
      expect(stub).to have_been_requested.once
    end

    it "does not apply to documents.preview, whose body is HTML" do
      stub_request(:get, "https://api.poli.page/v1/documents/doc_abc/preview")
        .to_return(status: 200, body: "<html></html>", headers: { "Content-Type" => "text/html" })
      expect(client.documents.preview("doc_abc").html).to eq("<html></html>")
    end
  end

  describe "thread safety smoke" do
    it "supports concurrent calls on a single client" do
      client = described_class.new(api_key: api_key, max_retries: 0)
      stub_request(:post, "https://api.poli.page/v1/render")
        .to_return(status: 200, body: DocumentDescriptorJSON.build)
      threads = Array.new(8) { Thread.new { client.render.document(project: "p", template: "t", data: {}) } }
      results = threads.map(&:value)
      expect(results).to all(be_a(PoliPage::DocumentDescriptor))
    end
  end
end
