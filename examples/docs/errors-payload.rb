require "json"
require "poli_page"

client = PoliPage::Client.new(api_key: ENV.fetch("POLI_PAGE_API_KEY"))

begin
  client.documents.get("doc_INV-001")
rescue PoliPage::Error => e
  payload = e.to_payload
  # In Rails: render json: payload, status: payload[:status] || 500
  puts "#{payload[:status] || 500} #{JSON.generate(payload)}"
end
