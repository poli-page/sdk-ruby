# Changelog

All notable changes to `poli-page` (the Poli Page SDK for Ruby) are documented
here.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).
Breaking releases (minor bumps while on 0.x) are summarized in
[MIGRATION.md](MIGRATION.md).

## [Unreleased]

### Added

- `short_side:` on `documents.thumbnails` and `PoliPage::ThumbnailOptions`: the short side of each page in pixels,
  whatever its orientation. `width:` is its deprecated name; the API refuses both together.
- A commit of main installs as a dependency (`gem "poli-page", git: …, ref: …`) with the version of the next
  release, 0.33.0.
- `client.render.preview(**input)` (`POST /v1/preview`) returns a `PoliPage::PreviewResult` (`html`, `page_count`):
  the preview HTML of a published template, with nothing stored or billed.
- `DocumentDescriptor#diagnostics`: what a render did without failing, as a list of `PoliPage::Diagnostic` (`kind`,
  `message`, `element_id` for `clipped`, `path` for `missing-asset` and `dropped-font`; the API also reports
  `missing-character`, `ignored-attribute` and `ignored-style`). A kind the SDK does not know is kept as is. It is
  `[]` when the API reports nothing, and nil when the body has no `diagnostics` (`documents.get`, or an older API).
- `client.auth.whoami` (`GET /v1/me`) returns a `PoliPage::Identity` (`auth`, `key`, `org`): who the client's key is,
  in which organization and environment.
- Known API codes `ACCOUNT_DELETION_SCHEDULED` and `ORGANIZATION_DELETION_SCHEDULED` (401),
  `ENVIRONMENT_NOT_FOUND` (404), `STORAGE_ERROR` and `TEMPLATE_HTML_MISSING` (500) in `PoliPage::ErrorCodes`.
- Known API code `UNSUPPORTED_FEATURE` (422, not retried) in `PoliPage::ErrorCodes`, answered by
  `render.document`, `render.pdf`, `render.pdf_stream`, `render_to_file`, `render.preview` and
  `documents.thumbnails`.
- The codes the SDK raises itself, as constants of `PoliPage::ErrorCodes`: `INVALID_OPTIONS`, `NETWORK_ERROR`,
  `TIMEOUT`, `DOWNLOAD_FAILED`, `INVALID_RESPONSE` and `IO_ERROR`.
- `DocumentDescriptor#delete_after` (ISO 8601 String, or nil when the document is never deleted) and
  `DocumentDescriptor#storage` (`"ephemeral"`, `"permanent"`, or any other value the API sends, kept as is), on the
  descriptors of `render.document` and `documents.get`. A body without them reads them as nil. An ephemeral
  document is deleted at `delete_after`: download the PDF right after the render if you need it.

### Changed

- **BREAKING**: `documents.thumbnails` takes only the keywords `short_side:`, `width:`, `format:`, `quality:` and `pages:`. Another
  keyword raises `ArgumentError`; it was forwarded to the API.
- `render_to_file` declares the render keywords. A missing or unknown one still raises `ArgumentError`, now before
  any parent directory is created.
- The SDK passes every SDK case of the API contract v0.33.0-dev.2 (contract format 6), with no skip list. The
  publish and upload routes are not exposed by this SDK, and the contract has no SDK case for them.
- The reference pages take their methods, params and error codes from the contract: `render.preview` and
  `auth.whoami` get a page, the parameters of `render.pdf`, `render.pdf_stream` and `documents.thumbnails` are
  listed, and each method lists the codes of its errors.

### Fixed

- RBS: `DocumentDescriptor#project_slug` and `#template_id` are `String?`, as the API may send them as null. A type
  check of your code now asks you to handle nil.
- The docs and comments say that `sandbox` documents expire at most 7 days after
  creation, not 30 days.

## [0.19.0] - 2026-12-05

### Added

- `PoliPage::DocumentDescriptor#sha256`: the SHA-256 of the PDF (hex), `nil` when the API does not send it
  (an API older than 0.19). Placed after `size_bytes`.
- `client.documents.proof(id)` returns a `PoliPage::DocumentProofResult` (`proof`, `jws`) with the proof of a
  document's generation and the same payload signed as a compact JWS. The SDK does not verify the signature.
- `client.documents.verify(sha256)` returns a `PoliPage::VerifyResult` listing the documents whose PDF has the
  hash, and `verify_bytes(bytes)` and `verify_file(path)` hash locally (the file is read in chunks, never
  uploaded) and call it.
- `PoliPage::FileReadError` (`io_error`, `Failed to read file: <reason>`): `verify_file` could not read the file.
  No status, never retried, no request sent.
- Known API codes `PROOF_NOT_AVAILABLE` (404) and `PROOF_SIGNING_UNAVAILABLE` (503, retried) in
  `PoliPage::ErrorCodes`.

### Changed

- CI and release workflows pin the API contract v0.19.0.

## [0.18.0] - 2026-12-04

### Added

- Known API codes `PROJECT_ROLE_REQUIRED` and `PROJECT_ACCESS_REQUIRES_PRO` (403, not retried) in
  `PoliPage::ErrorCodes`. They raise `PermissionDeniedError`, like `PROJECT_OUT_OF_SCOPE`.

### Changed

- CI and release workflows pin the API contract v0.18.0.

## [0.17.0] - 2026-12-01

Conformance with the Poli Page API contract v0.17.0

### Added

- `PoliPage::ErrorCodes::API_KEY_EXPIRED` (401): the key's expiry has passed.
  Create a new key in the dashboard and update `POLI_PAGE_API_KEY`. Raised as
  `AuthenticationError`, never retried.
- `PoliPage::ErrorCodes::PROJECT_OUT_OF_SCOPE` (403): the key is restricted to
  other projects than the one rendered. Raised as `PermissionDeniedError`,
  never retried. Distinct from the playground's `400 PROJECT_NOT_ALLOWED`.

### Changed

- CI pins the API contract `v0.17.0`. `INVALID_API_KEY` also covers a revoked
  key, a deleted environment and a disabled or deleted service account, and a
  document outside a restricted key's projects answers `404 DOCUMENT_NOT_FOUND`.

## [0.15.0] - 2026-11-17

Conformance with the Poli Page API contract v0.15.0
([poli-page/api-contract](https://github.com/poli-page/api-contract)). The
SDK shares its major.minor with the Poli Page API, so it moves from 0.13 to
0.15; there is no 0.14 (see [RELEASING.md](RELEASING.md#versions)). The
SDK's own code is unchanged from 0.13.0, which already passes the new cases.
No breaking change.

### Changed

- CI pins the API contract `v0.15.0`. Its format 2 lets a case set
  `expect.minCallMs`, the least time the whole call must take: the
  `timeout.hang` and `download.timeout` cases use it instead of a
  per-request `minGapMsBefore`. `spec/contract` reads format 2, times each
  call on the monotonic clock and fails a case that lasts less than its
  bound. The contract adds the retry rule R-WAIT-FULL: no wait ends early, so
  a retry delay lasts at least its delay and an attempt or download timeout
  fires no sooner than `timeout` after it started.

## [0.13.0] - 2026-11-02

Conformance with the Poli Page API contract v0.13.0
([poli-page/api-contract](https://github.com/poli-page/api-contract)). The
SDK now shares its major.minor with the Poli Page API, so it moves from 0.11
to 0.13. See [MIGRATION.md](MIGRATION.md#from-0110-to-0130).

### Added

- `invalid_response`: a 2xx answer whose body is not JSON, from a method that
  expects JSON (the API call of `render.document`, `render.pdf` and
  `render.pdf_stream`, `documents.get`, `documents.thumbnails`), raises
  `PoliPage::InvalidResponseError` with the code `invalid_response`, the
  message `Invalid response: HTTP <status> body is not JSON`, the real 2xx as
  `status`, the answer's `x-request-id` as `request_id`, and the JSON
  parser's error as `cause`. It is never retried, `retryable?` is `false`,
  and `on_error` fires with it. Such a body usually comes from a proxy or a
  captive portal between the SDK and the API.
- `io_error`: `render_to_file` raises `PoliPage::FileWriteError` when it
  cannot write the file (creating a parent directory, opening, writing or
  moving it into place). No status, the message
  `Failed to write PDF: <reason>` with Ruby's own error text, that error as
  `cause`, never retried.
- `to_payload` answers `status` 502 for `invalid_response`. The error's own
  `status` keeps the real 2xx.
- `scripts/release.sh` and the release workflow check that the API contract
  pinned for the tests has the release's major.minor (see
  [RELEASING.md](RELEASING.md)).

### Changed

- **BREAKING**: `Error#to_payload` returns `{ code:, message:, status:,
  requestId: }`: the `:request_id` key is renamed `:requestId`, the key every
  Poli Page SDK uses, so every framework integration answers the same JSON
  body (`"requestId"`). Read `payload[:requestId]` instead of
  `payload[:request_id]`. The other keys are unchanged.
- **BREAKING**: a 2xx whose body is not JSON (an empty body included) was
  `PoliPage::InternalError` (`INTERNAL_ERROR`,
  `response body was not valid JSON: …`); it is now `invalid_response`
  (above). A 2xx JSON value that is not an object stays `INTERNAL_ERROR`.
- **BREAKING**: `render_to_file` failures to write the file are now
  `io_error`, whatever the error. Before, `EACCES`, `ENOSPC`, `EISDIR`,
  `ENOENT` and `EROFS` were `PoliPage::InvalidOptionsError`
  (`invalid_options`, `failed to write to <path>: …`), and any other error
  (`ENOTDIR`, `EPERM`, `IOError`…) escaped as the raw Ruby exception.
- `render_to_file` writes to a temporary file in the target's directory and
  renames it over the target only once the PDF is complete. When anything
  fails (the render, the download or the write), the target is left as it
  was: an existing file keeps its content and a missing one is not created
  (before, a failure deleted the target). The directory and the temporary
  file are prepared before the render, so a path that cannot be written
  costs no render. A new file gets the usual mode (`0666` minus the umask);
  a replaced file keeps its own. When the target is a symbolic link, the file
  it points to gets the PDF and the link stays a link. An existing target
  that is not a regular file (a directory, a FIFO, a device, a socket)
  raises `io_error` with the message
  `Failed to write PDF: <path>: not a regular file`, and one that is not
  writable raises `io_error` too; both fail before any render and are not
  replaced. Because the PDF is renamed into place, `render_to_file` needs
  write permission on the target's directory, and a replaced file is a new
  file: it is owned by the user that runs the SDK, and a hard link to the
  old file keeps the old content.
- The presigned-URL download is bounded by the client's `timeout:`. For
  `render.pdf` and `download_pdf` it bounds the whole download, from the
  connection to the last byte. For `render.pdf_stream` and `render_to_file`
  it bounds the wait for the first byte of the PDF (connection, answer and
  first chunk together), then each wait for the next chunk (an idle
  timeout), so a large PDF read at the caller's pace is not cut off.
  Before, `timeout:` only bounded each socket operation of the download, so
  a slow storage could keep `render.pdf` going well past it.
- A download that outlasts its timeout raises `DOWNLOAD_FAILED` with the
  message `Failed to download PDF: timeout` (was
  `Failed to download PDF: network error`). No status, not retryable. A
  download whose connection closes before the announced `Content-Length`
  still raises `Failed to download PDF: network error`.
- A `timeout:` of zero or less makes the download fail at once with the
  timeout message, as it already made every API call time out.

## [0.11.0] - 2026-10-30

Conformance with the Poli Page API contract v1.3.0
([poli-page/api-contract](https://github.com/poli-page/api-contract)). See
[MIGRATION.md](MIGRATION.md#from-0100-to-0110).

### Changed

- **BREAKING**: the keys inside `data:` and `metadata:` are no longer
  renamed. They are sent exactly as you write them, at every depth: before,
  every key was camelized (`data: { invoice_number: 1 }` reached the template
  as `invoiceNumber`). `DocumentDescriptor#metadata` is returned exactly as
  the API stored it, with its String keys: before, every key was snake_cased
  and symbolized (`{ "customerId" => "c" }` came back as
  `{ customer_id: "c" }`), and two keys such as `someKey` and `some_key`
  collided. The SDK's own names (`project`, `template`, the descriptor's
  readers, the thumbnail options…) keep their Ruby spelling. See
  [MIGRATION.md](MIGRATION.md#payload-keys-are-no-longer-renamed).
- **BREAKING**: `QUOTA_EXCEEDED` and `OVERAGE_CAP_EXCEEDED` (429) and
  `STORAGE_ACCESS_DENIED` (502) are no longer retried, even with a
  `Retry-After` header, and `retryable?` returns `false` for them (it
  returned `true` for any 429 or 5xx). They last until the monthly reset or
  until the bucket access is restored, so the SDK used to wait up to 30 s per
  retry for nothing. `RATE_LIMIT_EXCEEDED` and every other 429 and 5xx are
  still retried. Code that requeues on `retryable?` stops requeueing these
  three.
- **BREAKING**: `retryable?` is `false` for every `DOWNLOAD_FAILED`
  (`PoliPage::DownloadError`), whatever the storage status: it was `true`
  with a storage 5xx or 429. The SDK never retried the download itself, and
  still does not.
- **BREAKING**: the error predicates read `status` and `code`, as the SDK
  specification defines them, instead of the error class: `auth_error?` is
  `status` 401 or 403, `rate_limit_error?` 429, `validation_error?` 400, and
  `network_error?` is `code` `network_error` or `timeout`. For API errors
  only the never-retried codes above change. A `DownloadError` now follows
  the storage's status: a 401 or 403 is an auth error (an expired presigned
  URL gets 403), a 429 a rate-limit error and a 400 a validation error; all
  three were `false` before.
- **BREAKING**: SDK error messages are the exact texts of the SDK
  specification, the same in every Poli Page SDK:
  - `invalid_options`: `apiKey is required` (was `api_key is required`).
  - `network_error` (`ConnectionError`): `Network request failed` (was the
    HTTP library's exception text, which stays available as `cause`).
  - `timeout` (`TimeoutError`): `Request timed out after <ms>ms`, the
    client's `timeout` in milliseconds (was `request timed out after <s>s`).
    `TimeoutError#timeout` is still in seconds.
  - `DOWNLOAD_FAILED`: `Failed to download PDF: HTTP <status>` (was
    `Failed to download: <status> <reason phrase>`), and
    `Failed to download PDF: network error` when the download gets no
    complete answer (was the HTTP library's text, now `cause`).
  - An error answer whose body is not JSON: `HTTP <status>` (was
    `HTTP <status>: response body was not valid JSON`); the code is still
    `INTERNAL_ERROR` with the real status.
  - `DownloadError.new` takes `status:` and `cause:` and builds its message
    from them; `message:` is optional. `ConnectionError.new`'s `message:` is
    optional too.
- **BREAKING**: `format:` and `orientation:` are no longer checked before the
  request (SDK specification §5.4: the SDK validates nothing else
  client-side). A value outside `PoliPage::PageFormat::FORMATS` or
  `portrait`/`landscape` is sent as given, and the API answers it with
  `PoliPage::ValidationError` (`400 VALIDATION_ERROR`) instead of the SDK
  raising `PoliPage::InvalidOptionsError` (`invalid_options`, which the
  specification keeps for the constructor). `PageFormat.valid?` and
  `Orientation.valid?` stay for callers who check their own input.
- `render.document`, `render.pdf`, `render.pdf_stream` and `render_to_file`
  raise `PoliPage::InvalidOptionsError` with code
  `PROJECT_REQUIRED_FOR_DOCUMENT` and message `project is required` before
  any request when `project:` is nil or empty (it was sent, and the API
  answered `400`).
- `Retry-After` is read as integer seconds or an HTTP-date (IMF-fixdate,
  RFC 850 or asctime) only, clamped to 0–30 s; a date's delay keeps its
  sub-second rest instead of being rounded down to whole seconds. Any other
  value (`1.5`, `-1`, `soon`) falls back to the backoff. `Retry-After-Ms` is
  ignored, as before.
- The client's `timeout` is one deadline for each whole attempt: opening the
  connection (DNS, TCP, a proxy's `CONNECT`, the TLS handshake), the request
  and the answer, body included. Before, it applied to each phase and each
  socket operation on its own, so a slow connection followed by a slow TLS
  handshake, or an answer that kept sending a byte now and then, could
  outlive it while the error still named `timeout`. The connection phase is
  now bounded by the time left, and a per-attempt watchdog thread closes the
  connection at the deadline.
- An answer's whole body is read inside its attempt. A 2xx cut mid-body is a
  `network_error` (`Network request failed`, the read error as `cause`), and
  one that stalls past `timeout` a `timeout`; both are retried. A 2xx body
  shorter than its `Content-Length` used to be accepted, then failed as
  `INTERNAL_ERROR` ("response body was not valid JSON"). A render whose 2xx
  answer is cut was already stored by the API, so its retry can store a
  second document.
- An error answer whose body fails while it is read is handled as a body
  that is not JSON: `INTERNAL_ERROR`, `HTTP <status>`, the real status and
  `x-request-id`, the read error as `cause`, and retried by its status (a 503
  yes, a 400 no). It never takes a code from the bytes received so far.
- `on_response` fires once the 2xx body is read, and never for a 2xx whose
  body failed.
- `PoliPage::Error#initialize` takes `cause:`; `Error#cause` returns it even
  when the error is raised outside the `rescue` that caught the original.
  Network errors, timeouts and download failures carry the HTTP library's
  exception there.
- `documents.preview` returns its HTML as a UTF-8 string, read in the
  `charset` of its `Content-Type` (UTF-8 when there is none). It was binary,
  `ASCII-8BIT`, so any non-ASCII character compared unequal to a UTF-8
  string.
- A 2xx whose body is not a JSON object (not JSON, empty, absent, or another
  JSON value) still raises `INTERNAL_ERROR`, not retried, but now fires
  `on_error` first, like every error the SDK raises, and keeps the parser's
  error as `cause`. An absent body raised a raw `TypeError` and a JSON array a
  raw `NoMethodError`.
- `documents.thumbnails` ignores thumbnail fields the SDK does not know,
  instead of raising `ArgumentError`, so the API can add fields.

### Fixed

- A GET or DELETE (`documents.get`, `documents.preview`, `documents.delete`)
  and the presigned-URL download are never sent again behind the SDK's
  back. `Net::HTTP` resends an idempotent request once by itself
  (`max_retries`, default 1) after a dropped connection, a read error or a
  read timeout: that attempt was not counted by the SDK's `max_retries` nor
  reported to `on_request`, a timed-out attempt lasted twice the `timeout`
  its error named, and the download, which must not be retried, could be
  fetched twice. The SDK now sets `max_retries = 0` on every connection.
  `Net::HTTP` never resent a POST by itself.
- A dropped connection (`EOFError`, `IOError`, `Errno::EPIPE`, …) was not
  translated and escaped as the raw Ruby exception, outside the retry loop;
  it is now a retried `network_error`. A dropped or timed-out download is
  `DOWNLOAD_FAILED`.
- A retry wait is never shorter than its delay: when `sleep` returns early,
  the SDK sleeps again for the rest, on the monotonic clock.
- An error raised by the caller's `pdf_stream` block (for example
  `Errno::ENOSPC` from writing the chunk) propagates unchanged instead of
  being wrapped.
- Docs: the retries page no longer claims the API deduplicates on
  `Idempotency-Key`. It does not: the key is stable across the retries of one
  call, and a render retried after a late 5xx, a `timeout` or a
  `network_error` can store a second document. The errors docs no longer
  list `QUOTA_EXCEEDED`, `OVERAGE_CAP_EXCEEDED` and `STORAGE_ACCESS_DENIED`
  as retried.

### Added

- Known error code `TEMPLATE_UNSAFE` (400: the template, a partial or an SVG
  asset holds an injection attempt; the message names it; not retried), next
  to `TEMPLATE_ERROR`.
- `spec/contract` runs every SDK case of the API contract against a local
  mock server over real sockets; CI pins the contract by commit
  (`poli-page/api-contract` action) and Dependabot proposes each new version.
  Run it locally with `POLI_CONTRACT=<path to contract.json> bundle exec rspec`.

## [0.10.0] - 2026-10-27

Environments contract: an API key carries its environment (`pp_{env}_…`,
e.g. `pp_sandbox_…`, `pp_live_…`, `pp_staging_…`) and a render uses the
project's copy published in that environment. Breaking, with no deprecation
window.

### Removed

- **BREAKING**: **`render.preview`** and its **`PreviewResult`** type. The
  API removed `POST /v1/render/preview` (a call now gets `404`).
  `documents.preview(id)` stays.
- **BREAKING**: **Inline mode**: the `InlineModeInput` type and raw HTML in
  `template:`. `template:` is always a slug.
- **BREAKING**: The **`version:`** keyword of `render.document`,
  `render.pdf`, `render.pdf_stream` and `render_to_file`, and with it draft
  rendering by an API key. Passing `version:` now raises `ArgumentError`.
- **BREAKING**: The **`version`** field of `DocumentDescriptor`.
- **BREAKING**: From `PoliPage::ErrorCodes`: `VERSION_NOT_FOUND`,
  `INVALID_VERSION_FORMAT`, `VERSION_REQUIRED`, `INVALID_VERSION_FOR_KEY_ENV`,
  `MISSING_PROJECT_OR_TEMPLATE`, `GONE` (the API answers `410 DOCUMENT_GONE`)
  and `PAYMENT_REQUIRED` (payment grace is `403 ORGANIZATION_PAYMENT_GRACE`).

### Changed

- **BREAKING**: `ProjectModeInput` is renamed **`RenderInput`** and is the
  only input type.
- The render body is built from the seven documented fields only
  (`project`, `template`, `data`, `metadata`, `format`, `orientation`,
  `locale`); unset optional fields are omitted. The SDK never sends an
  environment: the API resolves it from the key.
- `DocumentDescriptor#environment` is any environment name (`sandbox`,
  `live`, `staging`, …), returned unchanged. Response fields the SDK does not
  know are ignored instead of failing the `Data.define` constructor.
- `documents.thumbnails(id)` takes optional options: `width:` is no longer
  required (API default 400) and `format:` accepts `"webp"` (API default
  `"jpeg"`). With no option set the body is `{}`. `ThumbnailOptions.new`
  takes every field as optional.
- **BREAKING**: `documents.thumbnails(id)` no longer pre-checks `width`,
  `format`, `quality` or `pages`: an out-of-bounds option raises
  `PoliPage::ValidationError` (the API's `400 VALIDATION_ERROR`) instead of
  `PoliPage::InvalidOptionsError` before the request.
- `documents.delete` is documented as idempotent: the API answers `204` again
  for an already-deleted document, so a re-delete returns `nil`.
- README, docs site and `examples/demo.rb` follow the environments contract:
  the quick start and the demo render `getting-started`/`welcome` with a
  `sandbox` key and no version, "Authentication & environments" carries the
  key table and the key regex, and previews point to the playground
  (<https://play.poli.page>). The demo checks a pasted key against the key
  regex only and its last step is `not-found` (`404 TEMPLATE_NOT_FOUND`).
- The nightly integration workflow no longer passes a template version; it
  renders `getting-started`/`welcome` with the `POLI_PAGE_API_KEY` secret (a
  `pp_sandbox_` key).
- `MIGRATION.md` has a "From 0.9.x to 0.10.0" entry.

### Added

- `PoliPage::ErrorCodes`: `PUBLISH_IN_PROGRESS` (503, retried),
  `ENVIRONMENT_MISMATCH` (400), `PROJECT_NOT_IN_ENVIRONMENT` (404),
  `TEMPLATE_NOT_FOUND` (404), `DOCUMENT_GONE` (410), `ENVIRONMENT_PROTECTED`
  (403), `ORGANIZATION_PAYMENT_GRACE` (403), `EMPTY_DOCUMENT` (400),
  `STORAGE_ACCESS_DENIED` (502), `ORGANIZATION_MIGRATING` (503),
  `PROJECT_NOT_FOUND` (404), `TEMPLATE_ERROR` (400),
  `THUMBNAILS_NOT_AVAILABLE` (403), `RATE_LIMIT_EXCEEDED` (429),
  `RENDER_BODY_TOO_LARGE` (413), `DOCUMENT_TOO_LARGE` (413) and
  `RENDER_TIMEOUT` (504): 31 known API codes in all. The list stays open:
  `Error#code` is whatever string the API returns.
- A render held by a publish of the same project and environment gets
  `503 PUBLISH_IN_PROGRESS` with `Retry-After`; the existing retry policy
  retries it after that delay.

## [0.9.1] - 2026-06-22

### Fixed

- Declare `base64` as a runtime dependency. The SDK hands back base64-encoded
  thumbnail data (decoded by consumers with `Base64.decode64`) and ships an
  example that requires `base64`; on Ruby 3.4+, where `base64` is no longer a
  default gem, this surfaced as `LoadError -- base64` without the dependency.

## [0.9.0] - 2026-06-18

### Added — first release

- **`PoliPage::Client`** with `render` and `documents` namespaces, sync
  retry loop, hook firing, and thread-safe accessors.
- **`render.pdf`**, **`render.pdf_stream`** (block + Enumerator forms),
  **`render.preview`**, **`render.document`**.
- **`documents.get`**, **`documents.preview`**, **`documents.thumbnails`**,
  **`documents.delete`**.
- **`Client#render_to_file`** — streams the PDF straight to disk with
  bounded memory.
- **`DocumentDescriptor#download_pdf`** — fluent helper that fetches the
  PDF bytes from the descriptor's presigned URL.
- **Class hierarchy errors** rooted at `PoliPage::Error < StandardError`:
  `ValidationError` (400), `AuthenticationError` (401),
  `PermissionDeniedError` (403), `NotFoundError` (404), `GoneError` (410),
  `RateLimitError` (429), `APIError` (other 4xx/5xx),
  `InvalidOptionsError`, `ConnectionError`, `TimeoutError`,
  `DownloadError`, `InternalError`. Predicate helpers
  (`auth_error?`/`rate_limit_error?`/`validation_error?`/
  `network_error?`/`retryable?`) for users who prefer a single
  `rescue PoliPage::Error => e` clause.
- **`PoliPage::ErrorCodes`** module with the 21 known API code constants.
- **Auto retry** on 5xx, 429, network errors, and timeouts. Exponential
  backoff with jitter in `[0.5, 1.5)`; honours `Retry-After` (integer
  seconds or HTTP-date), capped at 30 s.
- **Auto-generated `Idempotency-Key`** (UUID v4) on every POST; override
  via per-call `idempotency_key:` kwarg.
- **Observability hooks**: `on_retry:` (receives `PoliPage::RetryEvent`)
  and `on_error:` (receives the `PoliPage::Error` directly). Hook
  exceptions never break the request.
- **Frozen `Data.define` value objects** for inputs and responses:
  `PreviewResult`, `DocumentDescriptor`, `DocumentPreviewResult`,
  `Thumbnail`, `ProjectModeInput`, `InlineModeInput`, `ThumbnailOptions`,
  `RetryEvent`.
- **`PageFormat::FORMATS`** and **`Orientation::ORIENTATIONS`** — frozen
  `Set`s of valid strings with `.valid?` predicates.
- **Zero runtime dependencies** — stdlib `Net::HTTP`, `JSON`, `URI`,
  `SecureRandom`, `Logger` only.
- **RBS signatures** under `sig/` for the public surface; checked via
  `bundle exec steep check` and `bundle exec rbs validate`.
- **YARD `@example` blocks** on every public method.
- **CI matrix**: Ruby 3.2 / 3.3 / 3.4 on Ubuntu, plus one job each on
  macOS and Windows with 3.4. RuboCop + Steep + RSpec + bundler-audit
  + gem build + install smoke.

### Requirements

Ruby >= 3.2.
