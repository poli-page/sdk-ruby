require "poli_page"

client = PoliPage::Client.new(api_key: ENV.fetch("POLI_PAGE_API_KEY"))

# The proof of a document's generation, and the same payload signed (JWS)
result = client.documents.proof("doc_INV-001")
result.proof.hashes.pdf_sha256 # => "ba7816bf..."
result.jws                     # => "eyJhbGci...", three dot-separated parts

# Did Poli Page render this PDF? The file is hashed here, never uploaded.
found = client.documents.verify_file("invoice.pdf")
found.matches.map(&:document_id)
