require "poli_page"

client = PoliPage::Client.new(api_key: ENV.fetch("POLI_PAGE_API_KEY"))

client.render.pdf(project: "billing", template: "invoice",
                  data: { invoiceNumber: "INV-001" }, idempotency_key: "render-INV-001-2026-05")
