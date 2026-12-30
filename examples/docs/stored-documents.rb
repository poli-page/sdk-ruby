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
