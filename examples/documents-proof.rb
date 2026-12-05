# frozen_string_literal: true

# Demonstrates: client.documents.proof - the proof of a document's
# generation, and the same payload signed by Poli Page (a compact JWS).
require "poli_page"

client = PoliPage::Client.new(api_key: ENV.fetch("POLI_PAGE_API_KEY"))

result = client.documents.proof("doc_INV-001")

# The proof also answers for a deleted or expired document: check `state`.
document = result.proof.document
puts "document #{document.id} (#{document.state}) rendered at #{document.created_at}"
puts "pdf sha256: #{result.proof.hashes.pdf_sha256}"

# The SDK does not verify the signature. To check it offline, fetch
# /.well-known/jwks.json and verify `result.jws` (ES256) with a JOSE library.
puts "jws: #{result.jws[0, 40]}..."
