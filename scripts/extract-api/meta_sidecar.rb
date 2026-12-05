# frozen_string_literal: true

require "time"

module MetaSidecar
  module_function

  def build(gem_version)
    {
      language: "ruby",
      package:  { kind: "rubygems", name: "poli-page", version: gem_version },
      extractedAt: Time.now.utc.iso8601,
      extractorVersion: "0.1.0",
      client: { name: "PoliPage::Client", kind: "class" },
      methods: [
        { slug: "render-pdf",           name: "client.render.pdf" },
        { slug: "render-pdf-stream",    name: "client.render.pdf_stream" },
        { slug: "render-document",      name: "client.render.document" },
        { slug: "documents-get",        name: "client.documents.get" },
        { slug: "documents-preview",    name: "client.documents.preview" },
        { slug: "documents-thumbnails", name: "client.documents.thumbnails" },
        { slug: "documents-delete",     name: "client.documents.delete" },
        { slug: "documents-proof",      name: "client.documents.proof" },
        { slug: "documents-verify",     name: "client.documents.verify" },
        { slug: "documents-verify-bytes", name: "client.documents.verify_bytes" },
        { slug: "documents-verify-file", name: "client.documents.verify_file" },
        { slug: "render-to-file",       name: "client.render_to_file" }
      ],
      errors: [
        "PoliPage::Error", "PoliPage::ValidationError", "PoliPage::AuthenticationError",
        "PoliPage::PermissionDeniedError", "PoliPage::NotFoundError", "PoliPage::GoneError",
        "PoliPage::RateLimitError", "PoliPage::APIError",
        "PoliPage::InvalidOptionsError", "PoliPage::ConnectionError",
        "PoliPage::TimeoutError", "PoliPage::DownloadError", "PoliPage::InvalidResponseError",
        "PoliPage::FileWriteError", "PoliPage::FileReadError", "PoliPage::InternalError"
      ].map { |c| { code: c } }
    }
  end
end
