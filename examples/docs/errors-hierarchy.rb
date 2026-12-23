require "poli_page"

client = PoliPage::Client.new(api_key: ENV.fetch("POLI_PAGE_API_KEY"))

begin
  client.render.pdf(project: "billing", template: "invoice", data: {})
rescue PoliPage::Error => e
  warn "#{e.class}: #{e.code} (request_id=#{e.request_id})"
end
