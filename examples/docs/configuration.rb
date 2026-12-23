require "logger"
require "poli_page"

client = PoliPage::Client.new(
  api_key:     ENV.fetch("POLI_PAGE_API_KEY"),
  timeout:     30,
  max_retries: 3,
  retry_delay: 0.25,
  logger:      Logger.new($stdout),
  on_retry:    ->(event) { puts "retry attempt #{event.attempt} after #{event.delay_ms}ms" }
)

client.auth.whoami
