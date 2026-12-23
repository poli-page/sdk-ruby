require "poli_page"
require "timeout"

client = PoliPage::Client.new(api_key: ENV.fetch("POLI_PAGE_API_KEY"))

begin
  pdf = Timeout.timeout(10) do
    client.render.pdf(project: "billing", template: "invoice", data: { invoiceNumber: "INV-001" })
  end
  File.binwrite("invoice.pdf", pdf)
rescue Timeout::Error
  # The SDK does NOT translate this into PoliPage::TimeoutError.
  warn "The render took more than 10 s"
end
