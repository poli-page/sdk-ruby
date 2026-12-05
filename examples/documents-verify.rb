# frozen_string_literal: true

# Demonstrates: client.documents.verify, verify_bytes and verify_file - find
# the Poli Page documents whose PDF has a given SHA-256. The PDF is hashed
# here and never uploaded.
require "poli_page"

client = PoliPage::Client.new(api_key: ENV.fetch("POLI_PAGE_API_KEY"))

# Hash a file on disk (read in chunks) and ask the API who issued it.
result = client.documents.verify_file("invoice.pdf")

# Or hash bytes you already hold, or send a hash you computed yourself.
client.documents.verify_bytes(File.binread("invoice.pdf"))
client.documents.verify("ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad")

# No match is an empty list, not an error. A match carries the document id and
# its state (`available`, `deleted` or `expired` today, an open set).
if result.matches.empty?
  puts "no document of this key's scope has this PDF"
else
  result.matches.each { |m| puts "#{m.document_id} (#{m.state}) rendered at #{m.created_at}" }
end
