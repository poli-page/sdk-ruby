# Poli Page SDK for Ruby

[![Gem](https://img.shields.io/gem/v/poli-page?style=flat&logo=ruby&logoColor=ffffff&label=Gem)](https://rubygems.org/gems/poli-page)
[![Downloads](https://img.shields.io/gem/dt/poli-page?style=flat&logo=ruby&logoColor=ffffff&label=Downloads)](https://rubygems.org/gems/poli-page)
[![Ci](https://img.shields.io/github/actions/workflow/status/poli-page/sdk-ruby/ci.yml?branch=main&style=flat&logo=githubactions&logoColor=ffffff&label=Ci)](https://github.com/poli-page/sdk-ruby/actions/workflows/ci.yml)
[![Codeql](https://img.shields.io/github/actions/workflow/status/poli-page/sdk-ruby/codeql.yml?branch=main&style=flat&logo=github&logoColor=ffffff&label=Codeql)](https://github.com/poli-page/sdk-ruby/actions/workflows/codeql.yml)
[![Coverage](https://img.shields.io/codecov/c/github/poli-page/sdk-ruby?style=flat&logo=codecov&logoColor=ffffff&label=Coverage)](https://codecov.io/gh/poli-page/sdk-ruby)
[![Ruby](https://img.shields.io/badge/Ruby-3.2%20%7C%203.3%20%7C%203.4-blue?style=flat&logo=ruby&logoColor=ffffff)](https://github.com/poli-page/sdk-ruby/blob/main/.github/workflows/ci.yml)
[![Types](https://img.shields.io/badge/Types-RBS-blue?style=flat&logo=ruby&logoColor=ffffff)](https://github.com/poli-page/sdk-ruby/tree/main/sig)
[![Style](https://img.shields.io/badge/Style-Rubocop-blue?style=flat&logo=ruby&logoColor=ffffff)](https://github.com/rubocop/rubocop)
[![Deps](https://img.shields.io/badge/Deps-up%20to%20date-brightgreen?style=flat&logo=ruby&logoColor=ffffff)](https://github.com/poli-page/sdk-ruby/network/dependencies)
[![Docs](https://img.shields.io/badge/Docs-online-brightgreen?style=flat&logo=readthedocs&logoColor=ffffff)](https://poli-page.github.io/sdk-ruby/)
[![License](https://img.shields.io/github/license/poli-page/sdk-ruby?style=flat&logo=gnu&logoColor=ffffff&label=License)](LICENSE)

Official Ruby SDK for [Poli Page](https://poli.page) — render polished PDFs
from HTML templates via the Poli Page API.

→ **Documentation**: <https://poli-page.github.io/sdk-ruby/>

## Install

<!-- example: examples/docs/gemfile.rb -->
```ruby
# Gemfile
gem "poli-page"

# Or, to use what main holds ahead of its release, install a commit of it:
# gem "poli-page", git: "https://github.com/poli-page/sdk-ruby.git", ref: "<commit sha>"
```

```sh
bundle install
# or
gem install poli-page
```

Requires Ruby **>= 3.2**.

The gem's one runtime dependency is `base64` (a bundled gem since Ruby
3.4, used to decode thumbnail data); everything else is the stdlib
(`net/http`, `json`, `uri`, `securerandom`, `logger`, `openssl`).

## Quick start

### Render a template by slug

Set `POLI_PAGE_API_KEY` to a `sandbox` key of a fresh organization
(`pp_sandbox_…`, see [Authentication & environments](#authentication--environments)),
then:

<!-- example: examples/docs/quick-start.rb -->
```ruby
require "poli_page"

client = PoliPage::Client.new(api_key: ENV.fetch("POLI_PAGE_API_KEY"))

pdf = client.render.pdf(
  project:  "getting-started",
  template: "welcome",
  data:     { name: "SDK Demo" }
)

puts "#{pdf.bytesize} bytes"
```

Every organization gets a `getting-started` project, published into its
`sandbox` environment when the organization is created, with a `welcome`
template. A sandbox key renders it with no setup, so the snippet above runs
as-is on a fresh organization. It is a normal, editable project: in an
organization that renamed it, deleted it or removed it from `sandbox`, the
API answers `404 PROJECT_NOT_FOUND` or `404 PROJECT_NOT_IN_ENVIRONMENT`, so
use a fresh organization to follow along.

There is no version to pick: a render uses the project's copy published in
the API key's environment. For your own templates, publish the project to
the environment of the key you render with, then swap the slugs:

<!-- example: examples/render-pdf.rb -->
```ruby
# frozen_string_literal: true

# Demonstrates: client.render.pdf — fetch the rendered PDF bytes in memory.
require "poli_page"

client = PoliPage::Client.new(api_key: ENV.fetch("POLI_PAGE_API_KEY"))

pdf = client.render.pdf(
  project:  "billing",
  template: "invoice",
  data:     { invoiceNumber: "INV-001", total: 1280 }
)

# `pdf` is a binary-encoded String of PDF bytes.
File.binwrite("invoice.pdf", pdf)
puts "wrote #{pdf.bytesize} bytes"
```

`client.render.preview` takes the same input and returns the preview HTML
(`html`, `page_count`) without storing or billing anything, e.g. for a live
preview while a user types:

<!-- example: examples/render-preview.rb -->
```ruby
# frozen_string_literal: true

# Demonstrates: client.render.preview — the preview HTML of a published
# template for one input, e.g. for a live preview while a user types.
# Nothing is stored and nothing is billed.
require "poli_page"

client = PoliPage::Client.new(api_key: ENV.fetch("POLI_PAGE_API_KEY"))

preview = client.render.preview(
  project:  "getting-started",
  template: "welcome",
  data:     { name: "SDK Demo" }
)

puts "#{preview.page_count} page(s), #{preview.html.length} chars"
File.write("preview.html", preview.html)
```

The API and this SDK render published templates only: to try a template or
inline HTML while you design it, use the playground: <https://play.poli.page>.

### Write a PDF to disk

<!-- example: examples/docs/quick-start-to-file.rb -->
```ruby
require "poli_page"

client = PoliPage::Client.new(api_key: ENV.fetch("POLI_PAGE_API_KEY"))

client.render_to_file(
  "./welcome.pdf",
  project: "getting-started", template: "welcome",
  data:    { name: "SDK Demo" }
)
```

`render_to_file` streams the response bytes to disk via
`render.pdf_stream` — bounded memory regardless of PDF size. Parent
directories are created on the fly. The PDF goes to a temporary file next
to the target, renamed over it once complete, so a failed render, download
or write leaves the target as it was. This needs write permission on the
target's directory, and a replaced file is a new file (your process owns
it; a hard link to the old one keeps the old content). A symbolic link is
followed: the file it points to gets the PDF. A target that is not a
regular file (a directory, a FIFO, a device) fails before any render with
`Failed to write PDF: <path>: not a regular file`. A file that cannot be written raises
`PoliPage::FileWriteError` (code `io_error`, message
`Failed to write PDF: <reason>`, the Ruby error as `cause`).

### Try it locally — runnable demo

```sh
ruby examples/demo.rb
```

The demo renders `getting-started`/`welcome`, walks the render and stored
document methods end-to-end and writes the results to `examples/output/`. First run prompts
for a `sandbox` key (`pp_sandbox_…`) and saves it to `.env` at the project
root. Subsequent runs are silent. The `POLI_PAGE_API_KEY` env var wins over
the file when set; `POLI_PAGE_BASE_URL` (optional) overrides the API host.

It walks nine steps: `render.pdf` → `render.pdf_stream` → `render_to_file`
→ `render.document` → `documents.get` → `documents.thumbnails` →
`documents.preview` → `documents.delete` → `not-found` (a render of a
template that does not exist, caught as `PoliPage::NotFoundError` with code
`TEMPLATE_NOT_FOUND`).

### Stream — for large PDFs or piping to S3 / HTTP responses

With a block, `pdf_stream` yields each chunk as it arrives. Without one, it
returns an `Enumerator` that composes with `Enumerable`:

<!-- example: examples/render-pdf-stream.rb -->
```ruby
# frozen_string_literal: true

# Demonstrates: client.render.pdf_stream — stream PDF chunks with bounded memory.
require "poli_page"

client = PoliPage::Client.new(api_key: ENV.fetch("POLI_PAGE_API_KEY"))

# Block form — pipe straight to a file. The block is yielded raw chunks
# (binary Strings) as they arrive from the presigned URL.
File.open("invoice.pdf", "wb") do |io|
  client.render.pdf_stream(
    project:  "billing",
    template: "invoice",
    data:     { invoiceNumber: "INV-001", total: 1280 }
  ) { |chunk| io.write(chunk) }
end

# Enumerator form — when no block is given. Useful for piping through
# Enumerable chains or summing bytes for logging.
total = client.render.pdf_stream(
  project:  "billing",
  template: "invoice",
  data:     { invoiceNumber: "INV-001", total: 1280 }
).sum(&:bytesize)
puts "streamed #{total} bytes"
```

## Working with stored documents

Every render produces a stored document, accessible via `document_id` for
later download or thumbnails. `render.pdf` and `render.pdf_stream` are
conveniences that chain a presigned-URL fetch internally to return bytes;
`render.document` returns just the descriptor (skip the auto-download
when you'll fetch the bytes later).

<!-- example: examples/docs/stored-documents.rb -->
```ruby
require "poli_page"

client = PoliPage::Client.new(api_key: ENV.fetch("POLI_PAGE_API_KEY"))

# 1. Render and store
doc = client.render.document(
  project:  "billing",
  template: "invoice",
  data:     { invoiceNumber: "INV-001" },
  metadata: { customerId: "cust_123" }   # your own audit data
)
# doc.document_id, doc.page_count, doc.size_bytes, doc.presigned_pdf_url, ...
# doc.metadata is returned as stored: { "customerId" => "cust_123" }
# The keys of data: and metadata: are sent exactly as written (no renaming).

# 2. Persist doc.document_id in your database
invoice = { id: "INV-001", document_id: doc.document_id }

# 3. Later, fetch a fresh presigned URL + download
fresh = client.documents.get(invoice[:document_id])
pdf   = fresh.download_pdf

# 4. Generate thumbnails (Starter+ tier)
thumbs = client.documents.thumbnails(doc.document_id, short_side: 320, format: "png")
puts "#{pdf.bytesize} bytes, #{thumbs.size} thumbnail(s)"

# 5. When done, soft-delete
client.documents.delete(doc.document_id)
```

The presigned URL has a 15-minute TTL. If `download_pdf` raises
`PoliPage::DownloadError` with `status: 403` from S3, call
`documents.get(id)` to refresh and retry. The client's `timeout:` also
bounds the download: the whole download for `download_pdf` and
`render.pdf`, and the wait for the first byte, then each wait for the next
chunk, for `render.pdf_stream` and `render_to_file`. Past it, `DownloadError` has the message
`Failed to download PDF: timeout`.

## Document integrity

Every stored document carries the SHA-256 of its PDF (`doc.sha256`, nil for
a document rendered by an API older than 0.19). Two kinds of call build on it:

<!-- example: examples/docs/document-integrity.rb -->
```ruby
require "poli_page"

client = PoliPage::Client.new(api_key: ENV.fetch("POLI_PAGE_API_KEY"))

# The proof of a document's generation, and the same payload signed (JWS)
result = client.documents.proof("doc_INV-001")
result.proof.hashes.pdf_sha256 # => "ba7816bf..."
result.jws                     # => "eyJhbGci...", three dot-separated parts

# Did Poli Page render this PDF? The file is hashed here, never uploaded.
found = client.documents.verify_file("invoice.pdf")
found.matches.map(&:document_id)
```

`proof` also answers for a deleted or expired document (`proof.document.state`
is `available`, `deleted` or `expired` today, an open set). The SDK does not
verify the signature: to check `jws` offline, fetch
`/.well-known/jwks.json` and use a JOSE library (the algorithm is ES256).
`verify_file(path)` hashes a regular file in chunks, `verify_bytes(bytes)`
hashes a String, and `verify(sha256)` takes a hash you computed yourself; each
answers with the documents of your key's scope whose PDF has that hash, newest
first (an empty list when none does). A file that cannot be read raises
`PoliPage::FileReadError` (code `io_error`, message `Failed to read file: <reason>`)
before any request.

## Authentication & environments

An API key belongs to exactly one environment of your organization, and its
text names that environment: a key is `pp_{env}_{32 lowercase hex}`, matching

```text
^pp_(?=[a-z][a-z0-9-]{0,19}_)[a-z][a-z0-9]*(?:-[a-z0-9]+)*_[0-9a-f]{32}$
```

The API resolves the environment from the key and renders the project's
copy published there; the SDK never sends an environment.

| Environment                           | Key            | Watermark | Counted |
| ------------------------------------- | -------------- | --------- | ------- |
| `sandbox` (every org)                 | `pp_sandbox_…` | yes       | no      |
| `live` (every org, deletable on Pro+) | `pp_live_…`    | no        | yes     |
| created on Pro+ (e.g. `staging`)      | `pp_staging_…` | no        | yes     |

"Counted" means the render counts toward the organization's monthly PDF
quota. `sandbox` renders are watermarked, are not counted, and their
documents expire at most 7 days after creation. There is no watermark option: a
template that wants a watermark outside `sandbox` uses the `poli-watermark`
class.

Standard and service keys share this one format. Every key hits the same
endpoint, `https://api.poli.page` by default or whatever you pass as
`base_url:` (see [Configuration](#configuration)). The SDK passes the key
through as a `Bearer` token and does not check its format.

`client.auth.whoami` tells who the key is: `identity.auth` (`key_type`,
`environment`, `role`, `projects`, …), `identity.key` and `identity.org`.

## Methods

| Method                                          | Returns                            | Description                                         |
| ----------------------------------------------- | ---------------------------------- | --------------------------------------------------- |
| `client.render.pdf(**input)`                    | `String` (binary bytes)            | Render a PDF, return bytes                          |
| `client.render.pdf_stream(**input) { \|c\| … }` | `Enumerator` or yields chunks      | Render and stream the response                      |
| `client.render.document(**input)`               | `PoliPage::DocumentDescriptor`     | Render and return descriptor (skip auto-download)   |
| `client.render.preview(**input)`                | `PoliPage::PreviewResult`          | Preview HTML, nothing stored or billed              |
| `client.documents.get(id)`                      | `PoliPage::DocumentDescriptor`     | Retrieve a stored document                          |
| `client.documents.preview(id)`                  | `PoliPage::DocumentPreviewResult`  | Stored document's paginated HTML                    |
| `client.documents.thumbnails(id, short_side:, …)`    | `Array<PoliPage::Thumbnail>`       | Page thumbnails (JPEG/PNG/WebP, base64)             |
| `client.documents.delete(id)`                   | `nil`                              | Soft-delete a stored document (idempotent)          |
| `client.documents.proof(id)`                    | `PoliPage::DocumentProofResult`    | The document's proof and its signed JWS             |
| `client.documents.verify(sha256)`               | `PoliPage::VerifyResult`           | The documents whose PDF has this SHA-256            |
| `client.documents.verify_bytes(bytes)`          | `PoliPage::VerifyResult`           | Hash the bytes here, then `verify`                  |
| `client.documents.verify_file(path)`            | `PoliPage::VerifyResult`           | Hash the file here (chunked), then `verify`         |
| `client.render_to_file(path, **input)`          | `nil`                              | Render and stream to disk                           |
| `client.auth.whoami`                            | `PoliPage::Identity`               | The key, its organization and environment           |

## Configuration

| Option        | Type                       | Default                    | Description                                  |
| ------------- | -------------------------- | -------------------------- | -------------------------------------------- |
| `api_key:`    | `String`                   | (required)                 | API key of one environment (`pp_{env}_…`)    |
| `base_url:`   | `String`                   | `"https://api.poli.page"`  | API base URL                                 |
| `max_retries:`| `Integer`                  | `2`                        | Max retry attempts on retryable errors       |
| `retry_delay:`| `Numeric` (seconds)        | `0.5`                      | Base delay before the first retry            |
| `timeout:`    | `Numeric` (seconds)        | `60`                       | Per-attempt timeout, body included; also bounds the PDF download |
| `logger:`     | `Logger` (any duck type)   | `nil`                      | Hook errors and DEBUG events here            |
| `on_request:` | `#call(PoliPage::RequestEvent)` | `nil`                 | Called before each HTTP attempt              |
| `on_response:`| `#call(PoliPage::ResponseEvent)` | `nil`                | Called on each 2xx answer                    |
| `on_retry:`   | `#call(PoliPage::RetryEvent)`| `nil`                    | Called when a retry is scheduled             |
| `on_error:`   | `#call(PoliPage::Error)`   | `nil`                      | Called when a call terminates in error       |
| `proxy:`      | `String` (URL)             | `nil` (uses env)           | Override HTTP proxy; e.g. `"http://u:p@host:8080"` |
| `ca_file:`    | `String` (path)            | `nil`                      | Custom CA bundle (corp MITM, private PKI)    |
| `ca_path:`    | `String` (path)            | `nil`                      | Custom CA directory (hashed cert dir)        |

`http_proxy`, `https_proxy`, and `no_proxy` environment variables are
honored automatically by `Net::HTTP`'s `:ENV` proxy resolution — no
configuration needed in the common case. Pass `proxy:` to override.
For TLS verification against a private CA (e.g. behind a corporate
MITM-terminating proxy), point `ca_file:` at a PEM bundle.

## Error handling

Errors are dispatched by class — the rescue-friendly path:

<!-- example: examples/docs/errors-by-class.rb -->
```ruby
require "logger"
require "poli_page"

client = PoliPage::Client.new(api_key: ENV.fetch("POLI_PAGE_API_KEY"))
logger = Logger.new($stderr)

begin
  client.render.pdf(project: "billing", template: "invoice", data: { invoiceNumber: "INV-001" })
rescue PoliPage::AuthenticationError, PoliPage::PermissionDeniedError => e
  logger.error("Check the API key: #{e.code}")
rescue PoliPage::RateLimitError => e
  logger.warn("Try again later (request #{e.request_id})")
rescue PoliPage::ValidationError => e
  logger.error("Bad input: #{e.message}")
rescue PoliPage::GoneError => e
  logger.warn("No longer available: #{e.code}")
rescue PoliPage::Error
  raise
end
```

Predicate helpers on the base class are kept for callers who prefer a
single `rescue PoliPage::Error => e` clause. They read `status` and `code`
(`auth_error?` is 401/403, `rate_limit_error?` 429, `validation_error?` 400,
`network_error?` `network_error`/`timeout`), so a `DownloadError` with a
storage 403 is an `auth_error?`:

<!-- example: examples/docs/errors-predicates.rb -->
```ruby
require "logger"
require "poli_page"

client = PoliPage::Client.new(api_key: ENV.fetch("POLI_PAGE_API_KEY"))
logger = Logger.new($stderr)

begin
  client.render.pdf(project: "billing", template: "invoice", data: { invoiceNumber: "INV-001" })
rescue PoliPage::Error => e
  if e.auth_error?
    logger.error("Check the API key")
  elsif e.rate_limit_error?
    logger.warn("Try again later")
  else
    logger.error("#{e.code} #{e.status} #{e.request_id}")
    raise unless e.retryable? # SDK already retried up to max_retries
  end
end
```

For lifecycle and billing failures, route the user to actionable messages
rather than treating them as opaque:

<!-- example: examples/docs/errors-codes.rb -->
```ruby
require "poli_page"

client = PoliPage::Client.new(api_key: ENV.fetch("POLI_PAGE_API_KEY"))

begin
  client.documents.get("doc_INV-001")
rescue PoliPage::Error => e
  case e.code
  when "ORGANIZATION_PAYMENT_GRACE" then warn "Subscription has unpaid invoices."
  when "ORGANIZATION_CANCELLED"     then warn "Subscription cancelled — service is read-only."
  when "ORGANIZATION_PURGED"        then warn "Organization has been purged."
  when "API_KEY_EXPIRED"            then warn "Key expired: create a new key in the dashboard and update POLI_PAGE_API_KEY."
  when "PROJECT_OUT_OF_SCOPE"       then warn "The key is restricted to other projects: use a key that includes this project."
  when "PROJECT_ROLE_REQUIRED"      then warn "Your role on this restricted project is too low (see requiredRole in the body): ask a maintainer of the project, or an owner or admin, for it."
  when "PROJECT_ACCESS_REQUIRES_PRO" then warn "Project-level access needs the Pro plan or above."
  when "DOCUMENT_NOT_FOUND"         then warn "Answer 404" # also a stored document outside a restricted key's projects
  when "DOCUMENT_GONE"              then warn "Answer 410" # deleted, or an expired sandbox document
  else
    raise
  end
end
```

The full list of known API codes lives in `PoliPage::ErrorCodes` (see
`lib/poli_page/error_codes.rb`).

A 2xx answer whose body is not JSON, which comes from something between
your app and the API (a proxy, a captive portal), raises
`PoliPage::InvalidResponseError` (code `invalid_response`, message
`Invalid response: HTTP <status> body is not JSON`) with the real 2xx as
`status`. It is not retried.

For framework integrations, `e.to_payload` returns the HTTP body to answer
with: exactly the keys `code:`, `message:`, `status:` and `requestId:`, the
same JSON in every Poli Page SDK. Its `status:` is the API status, 503 for
`network_error`, 504 for `timeout` and 502 for `invalid_response`.

<!-- example: examples/docs/errors-payload.rb -->
```ruby
require "json"
require "poli_page"

client = PoliPage::Client.new(api_key: ENV.fetch("POLI_PAGE_API_KEY"))

begin
  client.documents.get("doc_INV-001")
rescue PoliPage::Error => e
  payload = e.to_payload
  # In Rails: render json: payload, status: payload[:status] || 500
  puts "#{payload[:status] || 500} #{JSON.generate(payload)}"
end
```

→ Full error reference: <https://poli-page.github.io/sdk-ruby/reference/errors/>

## Cancellation

Ruby has no async cancellation primitive comparable to `AbortSignal`.
Three mechanisms are available:

- **Per-request timeout** via the constructor's `timeout:` option — the
  most common case.
- **`Timeout.timeout` wrapping** for caller-side deadlines:
  <!-- example: examples/docs/cancellation-timeout.rb -->
  ```ruby
  require "poli_page"
  require "timeout"

  client = PoliPage::Client.new(api_key: ENV.fetch("POLI_PAGE_API_KEY"))

  begin
    pdf = Timeout.timeout(10) do
      client.render.pdf(project: "billing", template: "invoice", data: { invoiceNumber: "INV-001" })
    end
    File.binwrite("invoice.pdf", pdf)
  rescue Timeout::Error
    # The SDK does NOT translate this into PoliPage::TimeoutError.
    warn "The render took more than 10 s"
  end
  ```
- **`Thread#raise`** from a sibling thread for advanced cases; the SDK's
  blocking `sleep` between retries honours the interrupt.

For streaming methods, the block is the cancellation point: `break` or
`raise` out of the block to stop reading mid-stream.

## Observability

Four hooks, `on_request:`, `on_response:`, `on_retry:` and `on_error:`, fire
at well-defined points. They're synchronous, optional, and never break the
request:

<!-- example: examples/docs/observability-hooks.rb -->
```ruby
require "logger"
require "poli_page"

logger = Logger.new($stdout)

client = PoliPage::Client.new(
  api_key:  ENV.fetch("POLI_PAGE_API_KEY"),
  logger:   logger,
  # Count retries in your metrics, report errors to your error tracker.
  on_retry: ->(event) { logger.warn("polipage.retry code:#{event.reason.code}") },
  on_error: ->(err)   { logger.error("polipage.error code:#{err.code}") }
)

client.render.pdf(project: "billing", template: "invoice", data: { invoiceNumber: "INV-001" })
```

Hook exceptions are swallowed — a broken metrics path never crashes a
render. The injected `logger:` works with any `Logger`-compatible object
(`lograge`, `ougai`, `semantic_logger`, etc.).

## Retries & idempotency

The SDK retries on **5xx**, **429**, **network errors**, and **timeouts**,
except `QUOTA_EXCEEDED`, `OVERAGE_CAP_EXCEEDED` and `STORAGE_ACCESS_DENIED`,
which wait cannot fix. The presigned-URL download is never retried.
Backoff is exponential (`retry_delay * 2**(attempt - 1)`) with jitter in
`[0.5, 1.5)`, replaced by `Retry-After` when the server provides it
(integer seconds or HTTP-date; clamped to 0–30 s). `timeout:` bounds each
attempt, body included, and every resend is one of these counted retries:
`Net::HTTP` never sends a request again on its own.

Every POST sends an auto-generated `Idempotency-Key` (UUID v4), the same on
every retry of one call; pass `idempotency_key:` to override. The API does
not deduplicate on it: a render retried after a late 5xx, a `timeout` or a
`network_error` can store a second document.

<!-- example: examples/docs/idempotency-key.rb -->
```ruby
require "poli_page"

client = PoliPage::Client.new(api_key: ENV.fetch("POLI_PAGE_API_KEY"))

client.render.pdf(project: "billing", template: "invoice",
                  data: { invoiceNumber: "INV-001" }, idempotency_key: "render-INV-001-2026-05")
```

## Type system

The gem ships RBS signatures under `sig/`. In CI, `spec/signatures_spec.rb`
checks that they declare the public modules, methods, keywords (and whether
each is required) and constants of `lib/`, and no others. Steep type-checks the
files of `lib/` listed in the `Steepfile` in its lenient mode, errors only: it does not
report a missing method or keyword, and neither check compares every declared
type with the code. The render methods take keyword arguments, so Ruby
checks them at call time — `Client#render.pdf` raises `ArgumentError`
before any request if `project:`, `template:`, or `data:` is omitted, or if
an unknown keyword (such as the removed `version:`) is passed.

For Sorbet users: `.rbi` shipping is a post-1.0 enhancement.

## Concurrency & thread-safety

A single `PoliPage::Client` instance is safe to share across threads.
Configuration is immutable after `#initialize`; each attempt opens its
own `Net::HTTP` connection (no pool or cache to size), plus a short-lived
thread that enforces `timeout:`.

<!-- example: examples/docs/concurrency.rb -->
```ruby
require "poli_page"

CLIENT = PoliPage::Client.new(api_key: ENV.fetch("POLI_PAGE_API_KEY")).freeze

pdfs = %w[INV-001 INV-002].map do |id|
  Thread.new { CLIENT.render.pdf(project: "billing", template: "invoice", data: { invoiceNumber: id }) }
end.map(&:value)
puts "rendered #{pdfs.sum(&:bytesize)} bytes"
```

Build the client once at boot. Don't construct a new client per request.

## Runtime support

- Ruby 3.2+ (CRuby/MRI).
- JRuby 9.4+ on a best-effort basis.
- Linux, macOS and Windows (see [Requirements](#requirements) for the CI matrix).

## Requirements

Ruby **>= 3.2**. Tested in CI against 3.2, 3.3, and 3.4 on Ubuntu, plus
one job each on macOS and Windows with 3.4.

## Documentation & support

- Platform docs: [docs.poli.page](https://docs.poli.page)
- SDK documentation: [poli-page.github.io/sdk-ruby](https://poli-page.github.io/sdk-ruby/)
- Sign up & generate API keys: [app.poli.page](https://app.poli.page)
- Issues: [github.com/poli-page/sdk-ruby/issues](https://github.com/poli-page/sdk-ruby/issues)

## License

[MIT](LICENSE) © Poli Page
