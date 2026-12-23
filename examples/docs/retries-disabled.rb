require "poli_page"

client = PoliPage::Client.new(
  api_key:     ENV.fetch("POLI_PAGE_API_KEY"),
  max_retries: 0
)

client.auth.whoami
