# frozen_string_literal: true

require "tmpdir"

require_relative "../support/contract_harness"

# The contract harness refuses what it cannot run, whatever POLI_CONTRACT is.
RSpec.describe PoliPageContract do
  def write_json(dir, value)
    path = File.join(dir, "contract.json")
    File.write(path, JSON.generate(value))
    path
  end

  describe ".load_contract" do
    it "loads formatVersion 6" do
      Dir.mktmpdir do |dir|
        expect(described_class.load_contract(write_json(dir, { "formatVersion" => 6 })))
          .to eq({ "formatVersion" => 6 })
      end
    end

    [5, 7].each do |version|
      it "rejects formatVersion #{version}, which it does not know" do
        Dir.mktmpdir do |dir|
          expect { described_class.load_contract(write_json(dir, { "formatVersion" => version })) }
            .to raise_error(PoliPageContract::ContractError, /formatVersion #{version} is not supported/)
        end
      end
    end

    it "rejects a file without formatVersion, or that is not JSON" do
      Dir.mktmpdir do |dir|
        expect { described_class.load_contract(write_json(dir, [])) }
          .to raise_error(PoliPageContract::ContractError, /no formatVersion/)
        File.write(File.join(dir, "bad.json"), "{")
        expect { described_class.load_contract(File.join(dir, "bad.json")) }
          .to raise_error(PoliPageContract::ContractError, /cannot be read as JSON/)
      end
    end
  end

  describe ".substitute" do
    it "replaces {{mock}} and {{httpDate+N}}" do
      allow(Time).to receive(:now).and_return(Time.utc(2026, 10, 21, 7, 28, 0))
      expect(described_class.substitute({ "a" => ["{{mock}}/x", "{{httpDate+2}}"] }, "http://127.0.0.1:1"))
        .to eq({ "a" => ["http://127.0.0.1:1/x", "Wed, 21 Oct 2026 07:28:02 GMT"] })
    end

    it "rejects any other placeholder" do
      expect { described_class.substitute("{{nope}}", "http://x") }
        .to raise_error(PoliPageContract::ContractError, /unknown contract placeholder \{\{nope\}\}/)
    end
  end

  describe ".runs?" do
    where_cases = {
      "a case with no requirement" => [nil, [], true],
      "a localProjectCheck case, as this SDK checks project" => ["localProjectCheck", [], true],
      "a cancellation case, this SDK not listed" => ["cancellation", %w[node go], false],
      "a cancellation case, this SDK listed" => ["cancellation", %w[ruby], true]
    }

    where_cases.each do |name, (requirement, sdks, runs)|
      it "answers #{runs} for #{name}" do
        kase = { "requires" => requirement }
        expect(described_class.runs?(kase, { "cancellationSdks" => sdks })).to be runs
      end
    end

    it "rejects a requirement it does not know" do
      expect { described_class.runs?({ "requires" => "x" }, {}) }
        .to raise_error(PoliPageContract::ContractError, /unknown case requirement/)
    end
  end

  describe ".expected_prefix" do
    let(:kase) do
      events = [{ "type" => "request" }, { "type" => "retry" }, { "type" => "request" }, { "type" => "retry" },
                { "type" => "request" }]
      { "expect" => { "events" => events, "requests" => [1, 2, 3], "result" => {} } }
    end

    it "keeps the events and requests up to the Nth retry event, and not the result" do
      events, requests, check_result = described_class.expected_prefix(kase.merge("stopAfterRetryEvents" => 1))
      expect(events.map { |e| e["type"] }).to eq(%w[request retry])
      expect([requests, check_result]).to eq([[1], false])
    end

    it "rejects a stop after more retries than the case has" do
      expect { described_class.expected_prefix(kase.merge("stopAfterRetryEvents" => 3)) }
        .to raise_error(PoliPageContract::ContractError, /fewer retries/)
    end
  end

  describe PoliPageContract::CaseRun do
    subject(:run) { described_class.new({}) }

    def with_call_ms(value)
      run.instance_variable_set(:@call_ms, value)
      run
    end

    it "has no bound to report when the case sets no minCallMs" do
      expect(with_call_ms(5).describe_call_duration(nil)).to be_nil
    end

    it "shows the bound when the call lasted at least that long, and the shortfall otherwise" do
      expect(with_call_ms(480).describe_call_duration(480)).to eq(480)
      expect(with_call_ms(479).describe_call_duration(480)).to eq("only 479 ms")
    end

    describe "client options" do
      def options_of(kase)
        described_class.new(kase).send(:client_options).except(:api_key, :base_url, :on_request, :on_retry)
      end

      it "passes the case's options, in seconds" do
        kase = { "options" => { "maxRetries" => 1, "retryDelayMs" => 20, "timeoutMs" => 1000 } }
        expect(options_of(kase)).to eq({ max_retries: 1, retry_delay: 0.02, timeout: 1.0 })
      end

      it "passes none when the case has no options, so the client's defaults apply" do
        expect(options_of({})).to eq({})
      end
    end

    describe "expected request headers" do
      let(:patterns) do
        { "Accept" => "^application/json$", "User-Agent" => "^poli-page-sdk-(node|ruby)/[0-9.]+$" }
      end
      let(:sent) { { "accept" => "application/json", "user-agent" => "poli-page-sdk-ruby/1.2.3" } }

      # Name of the case => the headers that differ from `sent`, and what the
      # description shows that differs from `patterns`.
      {
        "shows each pattern a sent header matches" => [{}, {}],
        "shows the sent value that does not match" => [{ "accept" => "text/html" }, { "Accept" => "text/html" }],
        "shows a missing header as nil" => [{ "accept" => nil }, { "Accept" => nil }],
        "refuses another SDK's User-Agent" =>
          [{ "user-agent" => "poli-page-sdk-node/1.2.3" }, { "User-Agent" => "poli-page-sdk-node/1.2.3" }]
      }.each do |name, (changed, shown)|
        it name do
          request = PoliPageSpec::MockHTTPServer::Recorded.new(headers: sent.merge(changed).compact)
          expect(run.send(:headers, request, patterns)).to eq(patterns.merge(shown))
        end
      end
    end

    describe "descriptor diagnostics (N-DESCRIPTOR)" do
      def normalized(diagnostics)
        fields = described_class::DESCRIPTOR_FIELDS.values.to_h { |reader| [reader, nil] }
        value = PoliPage::DocumentDescriptor.new(**fields, diagnostics: diagnostics, _client: nil)
        run.send(:descriptor, value)
      end

      it "is left out when the response has none" do
        expect(normalized(nil)).not_to have_key("diagnostics")
      end

      it "keeps each entry under its wire names, without an absent elementId or path" do
        entries = [
          PoliPage::Diagnostic.new(kind: "clipped", message: "m", element_id: "terms", path: nil),
          PoliPage::Diagnostic.new(kind: "missing-asset", message: "n", element_id: nil, path: "a.png")
        ]
        expect(normalized(entries)["diagnostics"]).to eq(
          [{ "kind" => "clipped", "message" => "m", "elementId" => "terms" },
           { "kind" => "missing-asset", "message" => "n", "path" => "a.png" }]
        )
      end
    end

    it "rejects a method this SDK does not expose" do
      kase = { "call" => { "method" => "documents.list", "args" => [] } }
      expect { described_class.new(kase).send(:call, nil) }
        .to raise_error(PoliPageContract::ContractError, /documents\.list/)
    end
  end
end
