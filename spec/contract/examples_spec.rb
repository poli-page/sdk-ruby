# frozen_string_literal: true

require "stringio"
require "tmpdir"

require_relative "../support/contract_harness"

# Every file of examples/, those the README and the docs pages show included, is
# run as written, with the API and the storage answered by the contract's success
# cases: a renamed method or keyword fails here. Needs POLI_CONTRACT, like
# contract_spec.rb.
module DocumentedExamples
  ROOT = File.expand_path("../..", __dir__)

  # demo.rb is the interactive walk-through and shared.rb its helpers.
  FILES = (Dir.glob("examples/{,docs/}*.rb", base: ROOT) - %w[examples/demo.rb examples/shared.rb]).freeze

  # Route => the case that answers it, and which of the case's responses.
  ROUTES = {
    [:post, %r{/v1/render\z}] => ["render.document.ok", 0],
    [:post, %r{/v1/preview\z}] => ["render.preview.ok", 0],
    [:get, %r{/storage/}] => ["render.pdf.ok", 1],
    [:get, %r{/v1/documents/[^/]+\z}] => ["documents.get.ok", 0],
    [:delete, %r{/v1/documents/[^/]+\z}] => ["documents.delete.ok", 0],
    [:get, %r{/v1/documents/[^/]+/preview\z}] => ["documents.preview.ok", 0],
    [:post, %r{/v1/documents/[^/]+/thumbnails\z}] => ["documents.thumbnails.ok", 0],
    [:get, %r{/v1/documents/[^/]+/proof\z}] => ["documents.proof.ok", 0],
    [:post, %r{/v1/integrity/verify\z}] => ["documents.verify.ok", 0],
    [:get, %r{/v1/me\z}] => ["auth.whoami.ok", 0]
  }.freeze

  # File of examples/docs/ => the error answers that reach each of its
  # branches, and what it prints then.
  ERROR_BRANCHES = {
    "errors-by-class" => [
      [401, "INVALID_API_KEY", "Check the API key: INVALID_API_KEY"],
      [429, "RATE_LIMIT_EXCEEDED", "Try again later"],
      [400, "VALIDATION_ERROR", "Bad input: mocked VALIDATION_ERROR"],
      [410, "DOCUMENT_GONE", "No longer available: DOCUMENT_GONE"],
      [410, "ORGANIZATION_PURGED", "No longer available: ORGANIZATION_PURGED"]
    ],
    "errors-predicates" => [
      [403, "FORBIDDEN", "Check the API key"],
      [429, "RATE_LIMIT_EXCEEDED", "Try again later"],
      [500, "INTERNAL_ERROR", "INTERNAL_ERROR 500"]
    ],
    "errors-codes" => [
      [403, "ORGANIZATION_PAYMENT_GRACE", "unpaid invoices"],
      [403, "ORGANIZATION_CANCELLED", "read-only"],
      [410, "ORGANIZATION_PURGED", "has been purged"],
      [401, "API_KEY_EXPIRED", "Key expired"],
      [403, "PROJECT_OUT_OF_SCOPE", "restricted to other projects"],
      [403, "PROJECT_ROLE_REQUIRED", "requiredRole"],
      [403, "PROJECT_ACCESS_REQUIRES_PRO", "needs the Pro plan"],
      [404, "DOCUMENT_NOT_FOUND", "Answer 404"],
      [410, "DOCUMENT_GONE", "Answer 410"]
    ],
    "errors-hierarchy" => [
      [404, "TEMPLATE_NOT_FOUND", "PoliPage::NotFoundError: TEMPLATE_NOT_FOUND"]
    ],
    "errors-payload" => [
      [404, "DOCUMENT_NOT_FOUND", '404 {"code":"DOCUMENT_NOT_FOUND"']
    ],
    "errors-rate-limit" => [
      [429, "RATE_LIMIT_EXCEEDED", "rate limited"]
    ]
  }.freeze

  # File of examples/docs/ => what it prints before it re-raises an error it has
  # no branch for.
  RE_RAISED = {
    "errors-by-class" => "",
    "errors-predicates" => "",
    "errors-codes" => "",
    "errors-rate-limit" => "render failed: TEMPLATE_NOT_FOUND"
  }.freeze

  # File of examples/docs/ => what it prints when every attempt times out.
  TIMEOUT_BRANCHES = {
    "cancellation-client-timeout" => "request timed out after 5s",
    "cancellation-example" => "render did not complete in time"
  }.freeze

  # The SDK swallows what a hook raises, so only its output shows a hook works.
  HOOK_OUTPUT = {
    "configuration" => ["retry attempt 2 after 0ms"],
    "observability-hooks" => ["polipage.retry code:INTERNAL_ERROR", "polipage.error code:INTERNAL_ERROR"]
  }.freeze
end

RSpec.describe PoliPage::Client do
  describe "documented examples" do
    before do
      raise "POLI_CONTRACT is not set: see CONTRIBUTING.md" unless PoliPageContract.suite

      allow(ENV).to receive(:fetch).and_call_original
      allow(ENV).to receive(:fetch).with("POLI_PAGE_API_KEY").and_return(PoliPageContract::TEST_API_KEY)
    end

    def answer(case_id, index)
      kase = PoliPageContract.suite.all_cases.find { |candidate| candidate["id"] == case_id }
      step = PoliPageContract.substitute(kase.fetch("responses").fetch(index), "https://s3.example")
      body = step.key?("json") ? JSON.generate(step["json"]) : step["text"] || step["base64"].to_s.unpack1("m")
      { status: step.fetch("status"), headers: step.fetch("headers", {}), body: body }
    end

    def stub_api_error(status, code)
      stub_request(:any, /api\.poli\.page/).to_return(
        status: status, headers: { "Content-Type" => "application/json", "Retry-After" => "0" },
        body: JSON.generate(code: code, message: "mocked #{code}")
      )
    end

    # Runs the file in a scratch directory that holds an `invoice.pdf`, its
    # constants kept apart, and what it prints collected in `out`.
    def run_example(file, out = StringIO.new)
      streams = [$stdout, $stderr]
      path = File.join(DocumentedExamples::ROOT, file)
      begin
        $stdout = $stderr = out
        Dir.mktmpdir do |dir|
          Dir.chdir(dir) do
            File.write("invoice.pdf", "%PDF-1.4")
            load path, Module.new
          end
        end
      ensure
        $stdout, $stderr = streams
      end
      out.string
    end

    describe "against successful answers" do
      before do
        DocumentedExamples::ROUTES.each do |(verb, url), (case_id, index)|
          stub_request(verb, url).to_return(answer(case_id, index))
        end
      end

      DocumentedExamples::FILES.each do |file|
        it "runs #{file}" do
          expect { run_example(file) }.not_to raise_error
        end
      end
    end

    DocumentedExamples::ERROR_BRANCHES.each do |name, answers|
      answers.each do |status, code, printed|
        it "runs the #{code} branch of examples/docs/#{name}.rb" do
          stub_api_error(status, code)

          expect(run_example("examples/docs/#{name}.rb")).to include(printed)
        end
      end
    end

    DocumentedExamples::RE_RAISED.each do |name, printed|
      it "lets examples/docs/#{name}.rb re-raise an error it has no branch for" do
        stub_api_error(404, "TEMPLATE_NOT_FOUND")
        out = StringIO.new

        expect { run_example("examples/docs/#{name}.rb", out) }.to raise_error(PoliPage::NotFoundError)
        expect(out.string).to include(printed)
      end
    end

    DocumentedExamples::HOOK_OUTPUT.each do |name, printed|
      it "runs the hooks of examples/docs/#{name}.rb" do
        stub_api_error(500, "INTERNAL_ERROR")
        out = StringIO.new

        expect { run_example("examples/docs/#{name}.rb", out) }.to raise_error(PoliPage::APIError)
        expect(out.string).to include(*printed)
      end
    end

    it "runs the deadline branch of examples/docs/cancellation-timeout.rb" do
      allow(Timeout).to receive(:timeout).and_call_original
      allow(Timeout).to receive(:timeout).with(10).and_raise(Timeout::Error)

      expect(run_example("examples/docs/cancellation-timeout.rb")).to include("took more than 10 s")
    end

    DocumentedExamples::TIMEOUT_BRANCHES.each do |name, printed|
      it "runs the timeout branch of examples/docs/#{name}.rb" do
        allow(PoliPage::Internal::HTTP).to receive(:sleep_at_least)
        stub_request(:any, /api\.poli\.page/).to_timeout

        expect(run_example("examples/docs/#{name}.rb")).to include(printed)
      end
    end

    it "kills the thread of examples/docs/cancellation-thread.rb when the render outlasts the wait" do
      worker = instance_double(Thread, join: nil, kill: nil)
      allow(Thread).to receive(:new).and_return(worker)

      run_example("examples/docs/cancellation-thread.rb")

      expect(worker).to have_received(:kill)
    end

    it "sends the retries and the last error of examples/docs/observability-metrics.rb to its hooks" do
      metrics = stub_const("Metrics", Module.new { def self.increment(_name, tags:) = tags })
      sentry = stub_const("Sentry", Module.new { def self.capture_exception(error) = error })
      allow(metrics).to receive(:increment)
      allow(sentry).to receive(:capture_exception)
      stub_api_error(500, "INTERNAL_ERROR")

      expect { run_example("examples/docs/observability-metrics.rb") }.to raise_error(PoliPage::APIError)
      expect(metrics).to have_received(:increment).with("polipage.retry", tags: { code: "INTERNAL_ERROR" }).twice
      expect(sentry).to have_received(:capture_exception).with(PoliPage::APIError).once
    end
  end
end
