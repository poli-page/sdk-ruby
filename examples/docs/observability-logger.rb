require "logger"
require "poli_page"

client = PoliPage::Client.new(
  api_key: ENV.fetch("POLI_PAGE_API_KEY"),
  logger:  Logger.new($stdout)
)

client.auth.whoami
