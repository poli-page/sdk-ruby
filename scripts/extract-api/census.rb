# frozen_string_literal: true

require "json"
require "tmpdir"

require_relative "pinned"
require_relative "../../lib/poli_page"

# What the reference takes from the census: the methods, params and error codes
# of the contract's contract.json, in the names surface.map gives them in this
# SDK. Types and descriptions still come from YARD.
class DocsCensus
  # How a helper, which has no route of its own, differs from the method it
  # calls. The contract's `localHelpers` does not list `renderToFile`.
  # `drops`: the verify helpers compute the hash, so the API has none to refuse.
  # `adds`: the helper takes the params of the method it calls, plus these.
  HELPERS = {
    "documents.verifyBytes" => { calls: "documents.verify", example: "documents-verify",
                                 drops: %w[VALIDATION_ERROR] },
    "documents.verifyFile" => { calls: "documents.verify", example: "documents-verify",
                                drops: %w[VALIDATION_ERROR], io_error: "PoliPage::FileReadError" },
    "renderToFile" => { calls: "render.pdfStream", adds: %w[path], io_error: "PoliPage::FileWriteError" }
  }.freeze

  # The methods that fetch the PDF from storage after the render.
  DOWNLOADS = %w[render.pdf render.pdfStream].freeze

  # `params` are the names the contract gives the method, nil for a helper whose
  # arguments are not the API's, and `local` the ones it leaves to each SDK.
  Entry = Data.define(:name, :slug, :display, :yard_path, :example, :params, :local) do
    # Fails when the documented params are not those of the contract.
    def check_params(documented)
      return unless params

      missing = params - documented
      raise "extractor: #{display}: no @param for #{missing.join(', ')}" unless missing.empty?

      unknown = documented - params - local
      raise "extractor: #{display}: @param #{unknown.join(', ')} is not in the contract" unless unknown.empty?
    end
  end

  # The contract at POLI_CONTRACT, or else the one api-contract.pin names.
  def self.load
    path = ENV.fetch("POLI_CONTRACT", "")
    return new(read_json(path)) unless path.empty?

    Dir.mktmpdir("poli-page-docs-") do |dir|
      path = File.join(dir, "contract.json")
      PinnedContract.download("contract.json", path)
      new(read_json(path))
    end
  end

  def self.read_json(path)
    JSON.parse(File.read(path, encoding: "UTF-8"))
  end

  def initialize(contract, surface = self.class.read_json(File.join(PinnedContract::ROOT, "surface.map")))
    @contract = contract
    @surface = surface
    @methods = contract.fetch("sdkMethods").to_h { |method| [method.fetch("method"), method] }
  end

  def entries
    @entries ||= (@methods.keys | @contract.fetch("localHelpers") | ["renderToFile"]).map { |name| entry(name) }
  end

  # The codes the API can answer, the reserved ones included.
  def api_codes
    @contract.fetch("policy").fetch("apiCodes").keys | @contract.fetch("reservedCodes").keys
  end

  # The codes the SDK raises itself: `aborted` only where a call can be cancelled.
  def sdk_codes
    policy = @contract.fetch("policy")
    codes = policy.fetch("sdkErrors").keys
    policy.fetch("cancellationSdks").include?(@surface.fetch("sdk")) ? codes : codes - ["aborted"]
  end

  # One row per error class a call of `name` can raise, with the codes it carries.
  def error_rows(name)
    raised(name).group_by(&:last).map do |klass, errors|
      by_status = errors.group_by(&:first).map do |status, same|
        codes = same.map { |_, code| code }.join(", ")
        status ? "HTTP #{status}: #{codes}" : codes
      end
      { code: klass, when: by_status.join(". ") }
    end
  end

  private

  def entry(name)
    helper = helper_for(name)
    parts = name.split(".").map { |part| underscore(part) }
    slug = parts.join("-").tr("_", "-")
    Entry.new(name: name, slug: slug, display: "client.#{parts.join('.')}", yard_path: yard_path(name),
              example: "#{helper&.dig(:example) || slug}.rb", params: entry_params(name, helper),
              local: @contract.fetch("localParams").map { |param| underscore(param) })
  end

  def helper_for(name)
    return if @methods.key?(name)

    HELPERS.fetch(name) { raise "extractor: unknown helper #{name}: describe it in DocsCensus::HELPERS" }
  end

  def entry_params(name, helper)
    return contract_params(name) unless helper

    contract_params(helper[:calls]) + helper[:adds] if helper[:adds]
  end

  def yard_path(name)
    namespace, method = name.include?(".") ? name.split(".") : [nil, name]
    type = namespace ? "Resources::#{@surface.fetch('types').fetch(namespace).first}" : "Client"
    "PoliPage::#{type}##{underscore(method)}"
  end

  # surface.map maps this SDK's name of a param to the contract's.
  def contract_params(name)
    ruby_names = @surface.fetch("params").invert
    @methods.fetch(name).fetch("params").map do |param|
      ruby_names.fetch(param.fetch("name")) { underscore(param.fetch("name")) }
    end
  end

  # [status, code, class] of every error of a call; no status for the SDK's own.
  def raised(name)
    helper = helper_for(name)
    return route_errors(name) unless helper

    errors = raised(helper[:calls]).reject { |_, code| helper.fetch(:drops, []).include?(code) }
    errors << [nil, "io_error", helper[:io_error]] if helper[:io_error]
    errors
  end

  def route_errors(name)
    route = @methods.fetch(name).fetch("route")
    rows = @contract.fetch("errors").select { |e| e["method"] == "*" || "#{e['method']} #{e['route']}" == route }
    errors = rows.sort_by { |e| [e["status"], e["code"]] }
                 .map { |e| [e["status"], e["code"], class_of(e["status"])] }
    with_sdk_errors(name, errors)
  end

  # What the SDK raises itself, which no route lists.
  def with_sdk_errors(name, errors)
    # A missing project is refused before the request, so the API's 400 never comes.
    if contract_params(name).include?("project")
      errors.reject! { |_, code| code == "PROJECT_REQUIRED_FOR_DOCUMENT" }
      errors << [nil, "PROJECT_REQUIRED_FOR_DOCUMENT", "PoliPage::InvalidOptionsError"]
    end
    errors << [nil, "network_error", "PoliPage::ConnectionError"] << [nil, "timeout", "PoliPage::TimeoutError"]
    if json_answer?(name)
      errors << [nil, "invalid_response", "PoliPage::InvalidResponseError"]
      errors << [nil, "INTERNAL_ERROR", "PoliPage::InternalError"]
    end
    errors << [nil, "DOWNLOAD_FAILED", "PoliPage::DownloadError"] if DOWNLOADS.include?(name)
    errors
  end

  def json_answer?(name)
    route = @methods.fetch(name).fetch("route")
    @contract.fetch("routes").any? do |r|
      "#{r['method']} #{r['path']}" == route && r["responses"].any? { |response| response["body"]["kind"] == "json" }
    end
  end

  def class_of(status)
    PoliPage::Internal::HTTP::STATUS_MAP.fetch(status, PoliPage::APIError).name
  end

  def underscore(name)
    name.gsub(/(?<=[a-z0-9])(?=[A-Z])/, "_").downcase
  end
end
