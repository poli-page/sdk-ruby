require "poli_page"

client = PoliPage::Client.new(
  api_key: ENV.fetch("POLI_PAGE_API_KEY"),
  timeout: 10
)

begin
  pdf = client.render.pdf(
    project:  "billing",
    template: "invoice",
    data:     { invoiceNumber: "INV-001" }
  )
  File.binwrite("invoice.pdf", pdf)
rescue PoliPage::TimeoutError
  warn "render did not complete in time"
end
