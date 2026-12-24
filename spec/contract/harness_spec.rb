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
    it "loads formatVersion 4" do
      Dir.mktmpdir do |dir|
        expect(described_class.load_contract(write_json(dir, { "formatVersion" => 4 })))
          .to eq({ "formatVersion" => 4 })
      end
    end

    [3, 5].each do |version|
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

    it "rejects a method this SDK does not expose" do
      kase = { "call" => { "method" => "documents.list", "args" => [] } }
      expect { described_class.new(kase).send(:call, nil) }
        .to raise_error(PoliPageContract::ContractError, /documents\.list/)
    end
  end
end
