require "poli_page"

client = PoliPage::Client.new(
  api_key: ENV.fetch("POLI_PAGE_API_KEY"),
  timeout: 5
)

begin
  pdf = client.render.pdf(
    project:  "billing",
    template: "invoice",
    data:     { invoiceNumber: "INV-001" }
  )
  File.binwrite("invoice.pdf", pdf)
rescue PoliPage::TimeoutError => e
  warn "request timed out after #{e.timeout}s"
end
