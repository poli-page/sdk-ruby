# frozen_string_literal: true

# Demonstrates: client.auth.whoami — who the client's key is, and in which
# organization and environment.
require "poli_page"

client = PoliPage::Client.new(api_key: ENV.fetch("POLI_PAGE_API_KEY"))

identity = client.auth.whoami

puts "#{identity.org.name} / #{identity.auth.environment} (#{identity.auth.key_type} key #{identity.key.name})"
# `projects` is nil when the key reaches every project.
puts "restricted to: #{identity.auth.projects.join(", ")}" if identity.auth.projects
