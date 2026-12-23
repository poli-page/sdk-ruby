require "poli_page"

client = PoliPage::Client.new(api_key: ENV.fetch("POLI_PAGE_API_KEY"))

invoice_pdf = client.render.pdf(
  project:     "billing",
  template:    "invoice",
  data:        { invoiceNumber: "INV-001", total: 1280 },
  format:      "A4",
  orientation: "portrait",
  metadata:    { customerId: "cust_123" }
)
File.binwrite("invoice.pdf", invoice_pdf)
