require "logger"
require "poli_page"

client = PoliPage::Client.new(api_key: ENV.fetch("POLI_PAGE_API_KEY"))
logger = Logger.new($stderr)

begin
  client.render.pdf(project: "billing", template: "invoice", data: { invoiceNumber: "INV-001" })
rescue PoliPage::Error => e
  if e.auth_error?
    logger.error("Check the API key")
  elsif e.rate_limit_error?
    logger.warn("Try again later")
  else
    logger.error("#{e.code} #{e.status} #{e.request_id}")
    raise unless e.retryable? # SDK already retried up to max_retries
  end
end
