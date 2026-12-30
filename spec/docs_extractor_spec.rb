# frozen_string_literal: true

require "yard"
require_relative "../scripts/extract-api/census"
require_relative "../scripts/extract-api/client_page"
require_relative "../scripts/extract-api/errors_page"
require_relative "../scripts/extract-api/method_pages"
require_relative "../scripts/extract-api/types_page"

# A census small enough to read the rules on.
module DocsCensusExample
  CONTRACT = {
    "sdkMethods" => [
      { "method" => "render.pdfStream", "route" => "POST /v1/render", "params" => [{ "name" => "project" }] },
      { "method" => "documents.thumbnails", "route" => "DELETE /v1/thumbnails",
        "params" => [{ "name" => "id" }, { "name" => "thumbnails" }] },
      { "method" => "documents.verify", "route" => "POST /v1/verify", "params" => [{ "name" => "sha256" }] }
    ],
    "localHelpers" => ["documents.verifyBytes", "documents.verifyFile"],
    "localParams" => %w[signal idempotencyKey],
    "errors" => [
      { "method" => "*", "route" => "*", "status" => 404, "code" => "NOT_FOUND" },
      { "method" => "POST", "route" => "/v1/render", "status" => 400, "code" => "PROJECT_REQUIRED_FOR_DOCUMENT" },
      { "method" => "POST", "route" => "/v1/render", "status" => 503, "code" => "PUBLISH_IN_PROGRESS" },
      { "method" => "POST", "route" => "/v1/render", "status" => 500, "code" => "INTERNAL_ERROR" },
      { "method" => "POST", "route" => "/v1/verify", "status" => 400, "code" => "VALIDATION_ERROR" }
    ],
    "routes" => [
      { "method" => "POST", "path" => "/v1/render", "responses" => [{ "body" => { "kind" => "json" } }] },
      { "method" => "DELETE", "path" => "/v1/thumbnails", "responses" => [{ "body" => { "kind" => "empty" } }] },
      { "method" => "POST", "path" => "/v1/verify", "responses" => [{ "body" => { "kind" => "json" } }] }
    ],
    "reservedCodes" => { "RESERVED" => 403 },
    "policy" => {
      "apiCodes" => { "NOT_FOUND" => 404 },
      "sdkErrors" => { "timeout" => {}, "aborted" => {} },
      "cancellationSdks" => ["node"]
    }
  }.freeze

  ALWAYS = { "ConnectionError" => "network_error", "TimeoutError" => "timeout" }.freeze
  JSON_ANSWER = { "InvalidResponseError" => "invalid_response", "InternalError" => "INTERNAL_ERROR" }.freeze
  RENDER = {
    "NotFoundError" => "HTTP 404: NOT_FOUND",
    "APIError" => "HTTP 500: INTERNAL_ERROR. HTTP 503: PUBLISH_IN_PROGRESS",
    "InvalidOptionsError" => "PROJECT_REQUIRED_FOR_DOCUMENT",
    **ALWAYS, **JSON_ANSWER, "DownloadError" => "DOWNLOAD_FAILED"
  }.freeze
  VERIFY = { "NotFoundError" => "HTTP 404: NOT_FOUND", **ALWAYS, **JSON_ANSWER }.freeze

  # Method => the rows of its errors table.
  ERROR_ROWS = {
    "render.pdfStream" => RENDER,
    "renderToFile" => { **RENDER, "FileWriteError" => "io_error" },
    "documents.thumbnails" => { "NotFoundError" => "HTTP 404: NOT_FOUND", **ALWAYS },
    "documents.verify" => { "ValidationError" => "HTTP 400: VALIDATION_ERROR", **VERIFY },
    "documents.verifyBytes" => VERIFY,
    "documents.verifyFile" => { **VERIFY, "FileReadError" => "io_error" }
  }.freeze
end

RSpec.describe DocsCensus do
  subject(:census) { described_class.new(DocsCensusExample::CONTRACT) }

  def entry(name)
    census.entries.find { |candidate| candidate.name == name }
  end

  DocsCensusExample::ERROR_ROWS.each do |name, rows|
    it "lists the errors of #{name}" do
      expected = rows.map { |klass, codes| { code: "PoliPage::#{klass}", when: codes } }

      expect(census.error_rows(name)).to eq(expected)
    end
  end

  {
    "render.pdfStream" => ["render-pdf-stream", "client.render.pdf_stream", "PoliPage::Resources::Render#pdf_stream",
                           "render-pdf-stream.rb"],
    "documents.verifyFile" => ["documents-verify-file", "client.documents.verify_file",
                               "PoliPage::Resources::Documents#verify_file", "documents-verify.rb"],
    "renderToFile" => ["render-to-file", "client.render_to_file", "PoliPage::Client#render_to_file",
                       "render-to-file.rb"]
  }.each do |name, names|
    it "names #{name} as this SDK writes it" do
      expect(entry(name).to_h.values_at(:slug, :display, :yard_path, :example)).to eq(names)
    end
  end

  it "refuses a helper of the contract it cannot describe" do
    contract = DocsCensusExample::CONTRACT.merge("localHelpers" => ["documents.verifyUrl"])

    expect { described_class.new(contract).entries }.to raise_error(/unknown helper documents.verifyUrl/)
  end

  [
    ["documents.thumbnails", %w[id], /no @param for options/],
    ["documents.thumbnails", %w[id options width], /@param width is not in the contract/],
    ["renderToFile", %w[path], /no @param for project/]
  ].each do |name, documented, message|
    it "refuses the params #{documented.join(", ")} of #{name}" do
      expect { entry(name).check_params(documented) }.to raise_error(message)
    end
  end

  it "accepts the params of the contract, under surface.map's names, and the local ones" do
    expect { entry("documents.thumbnails").check_params(%w[id options idempotency_key]) }.not_to raise_error
  end

  it "takes renderToFile's params from the method it calls, plus its path" do
    expect { entry("renderToFile").check_params(%w[path project idempotency_key]) }.not_to raise_error
  end

  it "lists the API's codes and those the SDK raises, without `aborted`" do
    expect([census.api_codes, census.sdk_codes]).to eq([%w[NOT_FOUND RESERVED], %w[timeout]])
  end

  # The docs build (docs.yml) sets no POLI_CONTRACT.
  it "reads the contract api-contract.pin names when POLI_CONTRACT is not set" do
    allow(ENV).to receive(:fetch).with("POLI_CONTRACT", "").and_return("")
    allow(PinnedContract).to receive(:download) do |_file, to|
      File.write(to, JSON.generate(DocsCensusExample::CONTRACT))
    end

    expect(described_class.load.api_codes).to eq(%w[NOT_FOUND RESERVED])
    expect(PinnedContract).to have_received(:download).with("contract.json", end_with("contract.json"))
  end
end

RSpec.describe ErrorsPage do
  known = ErrorsPage::API_CODES

  {
    "an API code with no description" => [[*known, "BRAND_NEW"], [], /no description of BRAND_NEW/],
    "an SDK code the page does not name" => [known, %w[new_failure], /no description of new_failure/],
    "a description of a code the census dropped" => [[], [], /is not in the census/]
  }.each do |title, (api_codes, sdk_codes, message)|
    it "refuses #{title}" do
      census = instance_double(DocsCensus, api_codes: api_codes, sdk_codes: sdk_codes)

      expect { described_class.check_codes(census) }.to raise_error(message)
    end
  end
end

# What the SDK exports and the hand-written docs name one by one.
RSpec.describe "The docs of the public surface" do # rubocop:disable RSpec/DescribeClass
  let(:root) { File.expand_path("..", __dir__) }
  let(:keywords) { PoliPage::Client.instance_method(:initialize).parameters.map { |_kind, name| "#{name}:" } }

  ["README.md", "docs/src/content/docs/concepts/configuration.mdx"].each do |page|
    it "names every keyword of Client.new in #{page}" do
      text = File.read(File.join(root, page), encoding: "UTF-8")

      expect(keywords.reject { |keyword| text.include?("`#{keyword}`") }).to eq([])
    end
  end

  it "shows the keywords and defaults of Client#initialize in the signature" do
    YARD::Registry.clear
    YARD.parse(%w[client internal/constants].map { |file| File.join(root, "lib/poli_page/#{file}.rb") })

    expect(ClientPage.signature).to eq(
      'PoliPage::Client.new(api_key:, base_url: "https://api.poli.page", max_retries: 2, retry_delay: 0.5, ' \
      "timeout: 60, logger: nil, on_request: nil, on_response: nil, on_retry: nil, on_error: nil, " \
      "proxy: nil, ca_file: nil, ca_path: nil)"
    )
  end

  it "lists every public value object on the types page" do
    values = PoliPage.constants.map { |name| PoliPage.const_get(name) }
                     .select { |value| value.is_a?(Class) && value < Data }

    expect(values.map(&:name) - TypesPage::PUBLIC_TYPES).to eq([])
  end
end

RSpec.describe MethodPages do
  {
    "Render a PDF. Stream it." => "Render a PDF.",
    "The preview, e.g. for a live preview. Nothing is stored." => "The preview, e.g. for a live preview.",
    "The id, i.e. `doc_1`, of it. Then more." => "The id, i.e. `doc_1`, of it."
  }.each do |doc, sentence|
    it "takes #{sentence.inspect} as a first sentence" do
      expect(described_class.first_sentence(doc)).to eq(sentence)
    end
  end

  it "shows the keywords of a documented splat in the signature" do
    YARD::Registry.clear
    YARD.parse(File.expand_path("../lib/poli_page/documents.rb", __dir__))
    thumbnails = YARD::Registry.at("PoliPage::Resources::Documents#thumbnails")

    expect(described_class.render_signature("client.documents.thumbnails", thumbnails))
      .to eq("client.documents.thumbnails(id, short_side: nil, width: nil, format: nil, quality: nil, pages: nil)")
  end
end
