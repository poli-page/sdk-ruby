require "poli_page"

client = PoliPage::Client.new(api_key: ENV.fetch("POLI_PAGE_API_KEY"))

client.render_to_file(
  "./welcome.pdf",
  project: "getting-started", template: "welcome",
  data:    { name: "SDK Demo" }
)
