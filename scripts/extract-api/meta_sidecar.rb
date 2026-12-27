# frozen_string_literal: true

require "time"

module MetaSidecar
  module_function

  def build(gem_version, census)
    {
      language: "ruby",
      package:  { kind: "rubygems", name: "poli-page", version: gem_version },
      extractedAt: Time.now.utc.iso8601,
      extractorVersion: "0.1.0",
      client: { name: "PoliPage::Client", kind: "class" },
      methods: census.entries.map { |entry| { slug: entry.slug, name: entry.display } },
      errors: (census.api_codes + census.sdk_codes).uniq.map { |code| { code: code } }
    }
  end
end
