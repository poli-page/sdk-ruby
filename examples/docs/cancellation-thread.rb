require "poli_page"

client = PoliPage::Client.new(api_key: ENV.fetch("POLI_PAGE_API_KEY"))

worker = Thread.new do
  pdf = client.render.pdf(
    project:  "billing",
    template: "invoice",
    data:     { invoiceNumber: "INV-001" }
  )
  File.binwrite("invoice.pdf", pdf)
end

# Cancel after 5 seconds.
worker.kill unless worker.join(5)
