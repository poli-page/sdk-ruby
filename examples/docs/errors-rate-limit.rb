require "poli_page"

client = PoliPage::Client.new(api_key: ENV.fetch("POLI_PAGE_API_KEY"))

begin
  pdf = client.render.pdf(
    project:  "billing",
    template: "invoice",
    data:     { invoiceNumber: "INV-001" }
  )
  File.binwrite("invoice.pdf", pdf)
rescue PoliPage::RateLimitError => e
  # Custom strategy beyond the SDK's built-in retries.
  warn "rate limited (request_id=#{e.request_id}); backing off"
rescue PoliPage::Error => e
  warn "render failed: #{e.code} (#{e.class})"
  raise
end
