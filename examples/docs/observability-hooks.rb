require "logger"
require "poli_page"

logger = Logger.new($stdout)

client = PoliPage::Client.new(
  api_key:  ENV.fetch("POLI_PAGE_API_KEY"),
  logger:   logger,
  # Count retries in your metrics, report errors to your error tracker.
  on_retry: ->(event) { logger.warn("polipage.retry code:#{event.reason.code}") },
  on_error: ->(err)   { logger.error("polipage.error code:#{err.code}") }
)

client.render.pdf(project: "billing", template: "invoice", data: { invoiceNumber: "INV-001" })
