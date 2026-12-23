require "poli_page"

CLIENT = PoliPage::Client.new(api_key: ENV.fetch("POLI_PAGE_API_KEY")).freeze

pdfs = %w[INV-001 INV-002].map do |id|
  Thread.new { CLIENT.render.pdf(project: "billing", template: "invoice", data: { invoiceNumber: id }) }
end.map(&:value)
puts "rendered #{pdfs.sum(&:bytesize)} bytes"
