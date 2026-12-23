# frozen_string_literal: true

# Demonstrates: client.render.preview — the preview HTML of a published
# template for one input, e.g. for a live preview while a user types.
# Nothing is stored and nothing is billed.
require "poli_page"

client = PoliPage::Client.new(api_key: ENV.fetch("POLI_PAGE_API_KEY"))

preview = client.render.preview(
  project:  "getting-started",
  template: "welcome",
  data:     { name: "SDK Demo" }
)

puts "#{preview.page_count} page(s), #{preview.html.length} chars"
File.write("preview.html", preview.html)
