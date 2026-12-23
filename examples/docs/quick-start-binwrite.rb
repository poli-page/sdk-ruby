require "poli_page"

client = PoliPage::Client.new(api_key: ENV.fetch("POLI_PAGE_API_KEY"))

pdf = client.render.pdf(
  project:  "getting-started",
  template: "welcome",
  data:     { name: "SDK Demo" }
)

File.binwrite("welcome.pdf", pdf)
