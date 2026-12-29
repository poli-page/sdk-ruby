# frozen_string_literal: true

RSpec.shared_examples "the API contract file" do
  let(:suite) { PoliPageContract.suite }
  let(:policy) { suite.policy }
  let(:constants) { PoliPage::Internal::Constants }

  it "has sdk cases and no case kind other than sdk and impl" do
    expect(suite.sdk_cases).not_to be_empty, 'the contract has no kind "sdk" case'
    expect(suite.all_cases.map { |kase| kase["kind"] }.uniq - %w[sdk impl]).to eq([])
  end

  it "allows every normalization this suite applies" do
    expect(PoliPageContract::NORMALIZATIONS_USED - policy.fetch("normalizations")).to eq([])
  end

  it "has a PoliPage::ErrorCodes constant for every reserved code" do
    known = PoliPage::ErrorCodes.constants.map { |name| PoliPage::ErrorCodes.const_get(name) }
    expect(suite.contract.fetch("reservedCodes").keys - known).to eq([])
  end

  it "has the SDK messages of the policy" do
    errors = policy.fetch("sdkErrors")
    expect(errors.dig("invalid_options", "message")).to eq(constants::MESSAGE_INVALID_OPTIONS)
    expect(errors.dig("network_error", "message")).to eq(constants::MESSAGE_NETWORK_ERROR)
    expect(errors.dig("timeout", "message")).to eq(constants::MESSAGE_TIMEOUT.sub("%<timeout_ms>d", "{timeoutMs}"))
    expect(errors.dig("DOWNLOAD_FAILED", "message")).to eq(constants::MESSAGE_DOWNLOAD_FAILED.sub("%<status>d",
                                                                                                  "{status}"))
    expect(errors.dig("DOWNLOAD_FAILED", "networkMessage")).to eq(constants::MESSAGE_DOWNLOAD_FAILED_NETWORK)
    expect(errors.dig("io_error", "message")).to eq(constants::MESSAGE_IO_ERROR.sub("%<reason>s", "{reason}"))
    expect(errors.dig("io_error", "readMessage")).to eq(constants::MESSAGE_IO_READ_ERROR.sub("%<reason>s", "{reason}"))
    expect(errors.dig("PROJECT_REQUIRED_FOR_DOCUMENT", "message")).to eq(constants::MESSAGE_PROJECT_REQUIRED)
  end

  it "has the client defaults of the contract" do
    expect(
      "baseUrl" => constants::DEFAULT_BASE_URL, "maxRetries" => constants::DEFAULT_MAX_RETRIES,
      "retryDelayMs" => constants::DEFAULT_RETRY_DELAY * 1000, "timeoutMs" => constants::DEFAULT_TIMEOUT * 1000
    ).to eq(policy.fetch("defaults"))
  end

  it "has the retry policy of the contract" do
    expect(constants::NON_RETRYABLE_CODES).to match_array(policy.fetch("nonRetryableCodes"))
    expect(constants::RETRY_AFTER_CAP * 1000).to eq(policy.fetch("retryAfterClampMs"))
  end
end

# One example per `kind: "sdk"` case, named by its id, then the check that
# they all passed. Include it in an `order: :defined` group.
RSpec.shared_examples "the API contract cases" do
  # The ids of the cases that passed, shared by the group's examples.
  def self.passed_ids
    @passed_ids ||= []
  end

  let(:passed_ids) { self.class.passed_ids }

  def check_case(kase)
    run = PoliPageContract::CaseRun.new(kase).run
    events, requests, check_result = PoliPageContract.expected_prefix(kase)
    aggregate_failures do
      expect(run.describe_requests(requests)).to eq(PoliPageContract.substitute(requests, run.origin))
      expect(run.describe_events(events)).to eq(events)
      check_call_duration(run, kase)
      check_result(run, kase) if check_result
    end
  end

  # `expect.minCallMs`: a case that sets none has no bound. A case stopped at
  # a retry event never sets one (sdk-specification.md §12.1).
  def check_call_duration(run, kase)
    min_call_ms = kase.dig("expect", "minCallMs")
    expect(run.describe_call_duration(min_call_ms)).to eq(min_call_ms)
  end

  def check_result(run, kase)
    expect(run.result).to eq(PoliPageContract.substitute(kase.dig("expect", "result"), run.origin))
  end

  PoliPageContract.suite.sdk_cases.each do |kase|
    it kase["id"] do
      unless PoliPageContract.suite.running_ids.include?(kase["id"])
        skip "policy.cancellationSdks does not list #{PoliPageContract::SDK_NAME}"
      end

      check_case(kase)
      passed_ids << kase["id"]
    end
  end

  # Last, as the group is `order: :defined`: a case that was filtered out,
  # skipped or failed is missing from the passed ids.
  it "passed every case this SDK runs" do
    expect(passed_ids).to match_array(PoliPageContract.suite.running_ids)
  end
end
