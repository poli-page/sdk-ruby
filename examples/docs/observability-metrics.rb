require "poli_page"

# Metrics stands for your StatsD or OpenTelemetry client, Sentry is the Sentry SDK.
client = PoliPage::Client.new(
  api_key:  ENV.fetch("POLI_PAGE_API_KEY"),
  on_retry: ->(event) { Metrics.increment("polipage.retry", tags: { code: event.reason.code }) },
  on_error: ->(err)   { Sentry.capture_exception(err) }
)

client.auth.whoami
