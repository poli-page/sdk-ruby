# frozen_string_literal: true

module PoliPageContract
  # One run of one `kind: "sdk"` case: a mock server answering the case's
  # `responses`, a client built with its `options`, the call, and what was
  # observed (recorded requests, `on_request` / `on_retry` events, result).
  class CaseRun
    # sdk-specification.md §7.1, the descriptor fields (N-DESCRIPTOR): wire
    # name to reader (§2: Ruby casing).
    DESCRIPTOR_FIELDS = {
      "documentId" => :document_id, "organizationId" => :organization_id, "projectId" => :project_id,
      "projectSlug" => :project_slug, "templateId" => :template_id, "templateSlug" => :template_slug,
      "environment" => :environment, "apiKeyId" => :api_key_id, "format" => :format,
      "orientation" => :orientation, "locale" => :locale, "pageCount" => :page_count,
      "sizeBytes" => :size_bytes, "sha256" => :sha256, "createdAt" => :created_at, "metadata" => :metadata,
      "presignedPdfUrl" => :presigned_pdf_url, "expiresAt" => :expires_at,
      "deleteAfter" => :delete_after, "storage" => :storage
    }.freeze

    DIAGNOSTIC_FIELDS = {
      "kind" => :kind, "message" => :message, "elementId" => :element_id, "path" => :path
    }.freeze

    # sdk-specification.md §7.9 (N-IDENTITY): wire name to reader.
    IDENTITY_AUTH_FIELDS = {
      "mode" => :mode, "keyType" => :key_type, "environment" => :environment, "role" => :role,
      "expiresAt" => :expires_at, "projects" => :projects
    }.freeze

    SERVICE_ACCOUNT_FIELDS = { "id" => :id, "name" => :name }.freeze

    IDENTITY_KEY_FIELDS = {
      "id" => :id, "name" => :name, "prefix" => :prefix, "preview" => :preview,
      "createdAt" => :created_at, "lastUsedAt" => :last_used_at
    }.freeze

    IDENTITY_ORG_FIELDS = {
      "id" => :id, "slug" => :slug, "name" => :name, "tier" => :tier, "lifecycleStatus" => :lifecycle_status
    }.freeze

    THUMBNAIL_FIELDS = {
      "page" => :page, "width" => :width, "height" => :height, "contentType" => :content_type, "data" => :data
    }.freeze

    # sdk-specification.md §7.7 and §7.8 (N-PROOF, N-VERIFY): wire name to reader.
    PROOF_FIELDS = {
      "iss" => :iss, "iat" => :iat, "type" => :type, "version" => :version, "engineVersion" => :engine_version
    }.freeze

    PROOF_DOCUMENT_FIELDS = {
      "id" => :id, "organizationId" => :organization_id, "projectId" => :project_id,
      "projectSlug" => :project_slug, "templateSlug" => :template_slug, "environment" => :environment,
      "createdAt" => :created_at, "pageCount" => :page_count, "sizeBytes" => :size_bytes,
      "format" => :format, "state" => :state
    }.freeze

    PROOF_HASHES_FIELDS = {
      "pdfSha256" => :pdf_sha256, "dataSha256" => :data_sha256, "bundleHash" => :bundle_hash
    }.freeze

    MATCH_FIELDS = {
      "documentId" => :document_id, "projectSlug" => :project_slug, "templateSlug" => :template_slug,
      "environment" => :environment, "createdAt" => :created_at, "state" => :state
    }.freeze

    UUID_V4 = /\A[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}\z/

    attr_reader :origin, :result, :events, :recorded, :call_ms

    def initialize(kase)
      @case = kase
      @api_key = kase.fetch("apiKey", TEST_API_KEY)
      @stop_after = kase["stopAfterRetryEvents"]
      @events = []
      @retries = 0
    end

    def run
      check_runnable!
      server = start_server
      begin
        @result = invoke
      ensure
        server.close
      end
      raise server.errors.first if server.errors.any?

      @recorded = server.requests
      self
    end

    # The recorded requests in the shape of `expected`. A field that breaks
    # the expectation keeps the observed value, so the diff shows it.
    def describe_requests(expected)
      first_key = @recorded.map { |request| request.headers["idempotency-key"] }.find { |key| key&.match?(UUID_V4) }
      @recorded.each_with_index.map do |request, index|
        describe_request(request, index, expected[index] || {}, first_key)
      end
    end

    # `expect.minCallMs` (format 2) as observed: the bound when the call lasted
    # at least that long, else `only <n> ms`. Nil when the case sets none.
    def describe_call_duration(min_call_ms)
      return nil if min_call_ms.nil?

      call_ms >= min_call_ms ? min_call_ms : "only #{call_ms} ms"
    end

    # The observed events, a delay inside an expected `{min, max}` range
    # shown as that range.
    def describe_events(expected)
      @events.each_with_index.map do |event, index|
        range = expected.dig(index, "delayMs")
        next event unless event["type"] == "retry" && range.is_a?(Hash)
        next event unless range["min"] <= event["delayMs"] && event["delayMs"] < range["max"]

        event.merge("delayMs" => range)
      end
    end

    private

    def check_runnable!
      if @case["call"].key?("cancelAfterMs")
        raise ContractError, "this SDK has no cancellation: cancelAfterMs cannot run"
      end

      PoliPageContract.substitute(@case, "http://127.0.0.1") # an unknown placeholder fails before any request
    end

    def start_server
      server = PoliPageSpec::MockHTTPServer.new(@case.fetch("responses"),
                                                render: ->(value) { PoliPageContract.substitute(value, server.origin) })
      @origin = server.origin
      server
    end

    def describe_request(request, index, want, first_key)
      item = { "method" => request.verb, "path" => request.target, "auth" => auth(request),
               "idempotencyKey" => idempotency(request.headers["idempotency-key"], first_key) }
      item.merge(describe_optional(request, index, want))
    end

    # The fields only some expected requests set.
    def describe_optional(request, index, want)
      item = {}
      item["json"] = json_body(request) if want.key?("json")
      item["headers"] = headers(request, want["headers"]) if want.key?("headers")
      item["minGapMsBefore"] = gap(index, want["minGapMsBefore"]) if want.key?("minGapMsBefore")
      item
    end

    def invoke
      catch(:poli_contract_stop) do
        client = PoliPage::Client.new(**client_options)
        { "ok" => true, "value" => timed_call(client) }
      rescue ContractError
        raise
      rescue StandardError => e
        { "ok" => false, "error" => normalize_error(e) }
      end
    end

    # Times `call.method` on the monotonic clock (sdk-specification.md §12.1),
    # from just before it starts, the client already built, to its return or
    # throw (for `render.pdfStream`, the end of the stream). It stops before
    # the harness compares anything or closes the mock.
    def timed_call(client)
      started = Process.clock_gettime(Process::CLOCK_MONOTONIC)
      begin
        call(client)
      ensure
        # N-DURATION-MS: whole milliseconds.
        @call_ms = ((Process.clock_gettime(Process::CLOCK_MONOTONIC) - started) * 1000).round
      end
    end

    # A case without `options` passes none, so the client's defaults apply.
    def client_options
      {
        api_key: @api_key, base_url: @origin,
        on_request: ->(event) { @events << { "type" => "request", "attempt" => event.attempt } },
        on_retry: method(:on_retry)
      }.merge(case_options)
    end

    def case_options
      options = @case["options"]
      return {} if options.nil?

      {
        max_retries: options.fetch("maxRetries"),
        retry_delay: options.fetch("retryDelayMs") / 1000.0,
        timeout: options.fetch("timeoutMs") / 1000.0
      }
    end

    # `delay_ms` is already integer milliseconds (N-DURATION-MS). The SDK has
    # no cancellation: the call is abandoned with `throw`, which the SDK's
    # hook guard (`rescue StandardError`) lets through.
    def on_retry(event)
      @events << { "type" => "retry", "attempt" => event.attempt, "delayMs" => event.delay_ms }
      @retries += 1
      throw :poli_contract_stop if @retries == @stop_after
    end

    def call(client)
      method = @case.dig("call", "method")
      args = PoliPageContract.substitute(@case.dig("call", "args"), @origin)
      invoker = INVOKERS.fetch(method) { raise ContractError, "unknown SDK method in the contract: #{method}" }
      instance_exec(client, args, &invoker)
    end

    INVOKERS = {
      "render.pdf" => ->(client, args) { bytes(client.render.pdf(**kwargs(args, 0))) },
      "render.pdfStream" => lambda do |client, args|
        body = +""
        client.render.pdf_stream(**kwargs(args, 0)) { |chunk| body << chunk }
        bytes(body)
      end,
      "render.document" => ->(client, args) { descriptor(client.render.document(**kwargs(args, 0))) },
      "render.preview" => ->(client, args) { preview(client.render.preview(**kwargs(args, 0))) },
      "auth.whoami" => ->(client, _args) { identity(client.auth.whoami) },
      "documents.get" => ->(client, args) { descriptor(client.documents.get(string_arg(args, 0))) },
      "documents.preview" => ->(client, args) { preview(client.documents.preview(string_arg(args, 0))) },
      "documents.thumbnails" => lambda do |client, args|
        thumbnails(client.documents.thumbnails(string_arg(args, 0), **kwargs(args, 1)))
      end,
      "documents.proof" => ->(client, args) { proof(client.documents.proof(string_arg(args, 0))) },
      "documents.verify" => ->(client, args) { verify_result(client.documents.verify(string_arg(args, 0))) },
      "documents.delete" => lambda do |client, args|
        client.documents.delete(string_arg(args, 0))
        nil # N-DELETE-NULL
      end
    }.freeze
    private_constant :INVOKERS

    # An input object as Ruby keyword arguments: its top-level keys in Ruby
    # casing (§2), nested values unchanged.
    def kwargs(args, index)
      value = args[index]
      return {} if value.nil?
      raise ContractError, "call.args[#{index}] must be an object" unless value.is_a?(Hash)

      value.to_h { |key, item| [PoliPage::Internal::Wire.camel_to_snake(key).to_sym, item] }
    end

    def string_arg(args, index)
      value = args[index]
      raise ContractError, "call.args[#{index}] must be a string" unless value.is_a?(String)

      value
    end

    # N-BYTES.
    def bytes(data)
      { "sha256" => Digest::SHA256.hexdigest(data), "length" => data.bytesize }
    end

    # `expect.requests[].headers`: each expected name shows its pattern when
    # the sent value matches it, else the sent value (nil when missing). The
    # contract's User-Agent pattern accepts any SDK, so the SDK's own name is
    # checked too.
    def headers(request, patterns)
      patterns.to_h do |name, pattern|
        sent = request.headers[name.downcase]
        matches = sent&.match?(Regexp.new(pattern))
        matches &&= sent.start_with?("poli-page-sdk-#{SDK_NAME}/") if name.casecmp?("User-Agent")
        [name, matches ? pattern : sent]
      end
    end

    # N-DESCRIPTOR: the §7.1 fields under their wire names, values as the
    # SDK returns them (`metadata` included: it must come back unchanged).
    # A nil `storage` is left out, and a nil `deleteAfter` with it.
    def descriptor(value)
      fields = DESCRIPTOR_FIELDS.transform_values { |reader| value.public_send(reader) }
      fields["diagnostics"] = value.diagnostics.map { |entry| diagnostic(entry) } unless value.diagnostics.nil?
      return fields unless fields["storage"].nil?

      fields.delete("storage")
      fields.delete("deleteAfter") if fields["deleteAfter"].nil?
      fields
    end

    def diagnostic(value)
      DIAGNOSTIC_FIELDS.transform_values { |reader| value.public_send(reader) }.compact
    end

    # N-IDENTITY: `{ auth, key, org }` with the §7.9 fields only.
    def identity(value)
      auth = IDENTITY_AUTH_FIELDS.transform_values { |reader| value.auth.public_send(reader) }
      account = value.auth.service_account
      auth["serviceAccount"] = account && SERVICE_ACCOUNT_FIELDS.transform_values { |r| account.public_send(r) }
      { "auth" => auth,
        "key" => IDENTITY_KEY_FIELDS.transform_values { |reader| value.key.public_send(reader) },
        "org" => IDENTITY_ORG_FIELDS.transform_values { |reader| value.org.public_send(reader) } }
    end

    # N-PREVIEW.
    def preview(value)
      { "html" => value.html, "pageCount" => value.page_count }
    end

    # N-PROOF: `{ proof, jws }` with the §7.7 fields only.
    def proof(value)
      payload = value.proof
      body = PROOF_FIELDS.transform_values { |reader| payload.public_send(reader) }
      body["document"] = PROOF_DOCUMENT_FIELDS.transform_values { |reader| payload.document.public_send(reader) }
      body["hashes"] = PROOF_HASHES_FIELDS.transform_values { |reader| payload.hashes.public_send(reader) }
      { "proof" => body, "jws" => value.jws }
    end

    # N-VERIFY: `{ matches }` with the §7.8 fields only.
    def verify_result(value)
      matches = value.matches.map { |match| MATCH_FIELDS.transform_values { |reader| match.public_send(reader) } }
      { "matches" => matches }
    end

    # N-THUMBS-ARRAY: the SDK already returns the unwrapped array.
    def thumbnails(value)
      value.map { |thumb| THUMBNAIL_FIELDS.transform_values { |reader| thumb.public_send(reader) } }
    end

    # N-STATUS-NULL, N-REQID-NULL: `status` and `request_id` are already nil
    # when absent. Anything that is not a PoliPage::Error shows in the diff.
    def normalize_error(error)
      return foreign_error(error) unless error.is_a?(PoliPage::Error)

      {
        "code" => error.code, "status" => error.status, "message" => error.message,
        "requestId" => error.request_id, "retryable" => error.retryable?,
        "isAuthError" => error.auth_error?, "isRateLimitError" => error.rate_limit_error?,
        "isValidationError" => error.validation_error?, "isNetworkError" => error.network_error?
      }
    end

    def foreign_error(error)
      {
        "code" => "not a PoliPage::Error", "status" => nil, "message" => "#{error.class}: #{error.message}",
        "requestId" => nil, "retryable" => false, "isAuthError" => false, "isRateLimitError" => false,
        "isValidationError" => false, "isNetworkError" => false
      }
    end

    def auth(request)
      authorization = request.headers["authorization"]
      return "none" if authorization.nil?
      return "bearer" if authorization == "Bearer #{@api_key}"

      "unexpected Authorization: #{authorization}"
    end

    def idempotency(key, first_key)
      return "absent" if key.nil?
      return "not a lowercase UUID v4: #{key}" unless key.match?(UUID_V4)
      return "stable" if key == first_key

      "changed: #{first_key} then #{key}"
    end

    def json_body(request)
      JSON.parse(request.body)
    rescue JSON::ParserError
      "body is not JSON: #{request.body.inspect}"
    end

    # N-DURATION-MS: the gap is compared in integer milliseconds, so a timer
    # waking a fraction of a millisecond early is not a short wait.
    def gap(index, min_gap)
      gap_ms = index.positive? ? ((@recorded[index].at - @recorded[index - 1].at) * 1000).round : 0
      gap_ms >= min_gap ? min_gap : "only #{gap_ms} ms"
    end
  end

  # (events, requests, check_result) of `kase`, cut at its
  # `stopAfterRetryEvents`-th retry event: compare those, not the result.
  def self.expected_prefix(kase)
    events = kase.dig("expect", "events")
    requests = kase.dig("expect", "requests")
    stop = kase["stopAfterRetryEvents"]
    return [events, requests, true] if stop.nil?

    cut = events[0..retry_event_index(events, stop)]
    [cut, requests.first(cut.count { |event| event["type"] == "request" }), false]
  end

  def self.retry_event_index(events, stop)
    indexes = events.each_index.select { |index| events[index]["type"] == "retry" }
    indexes[stop - 1] or raise ContractError, "stopAfterRetryEvents #{stop}: the case has fewer retries"
  end
end
