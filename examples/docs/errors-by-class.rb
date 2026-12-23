require "logger"
require "poli_page"

client = PoliPage::Client.new(api_key: ENV.fetch("POLI_PAGE_API_KEY"))
logger = Logger.new($stderr)

begin
  client.render.pdf(project: "billing", template: "invoice", data: { invoiceNumber: "INV-001" })
rescue PoliPage::AuthenticationError, PoliPage::PermissionDeniedError => e
  logger.error("Check the API key: #{e.code}")
rescue PoliPage::RateLimitError => e
  logger.warn("Try again later (request #{e.request_id})")
rescue PoliPage::ValidationError => e
  logger.error("Bad input: #{e.message}")
rescue PoliPage::GoneError => e
  logger.warn("No longer available: #{e.code}")
rescue PoliPage::Error
  raise
end
