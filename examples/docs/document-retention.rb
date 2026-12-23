require "poli_page"

client = PoliPage::Client.new(api_key: ENV.fetch("POLI_PAGE_API_KEY"))

doc = client.documents.get("doc_INV-001")

doc.storage      # => "ephemeral"
doc.delete_after # => "2026-12-27T10:00:00.000Z"
