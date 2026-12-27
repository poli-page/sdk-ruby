# frozen_string_literal: true

# A file of the contract repository at the commit api-contract.pin names, for the
# docs extractor and the tests. Needs curl and the network.
module PinnedContract
  ROOT = File.expand_path("../..", __dir__)

  # Outlasts a short outage of the download host: a try every 5 s for a minute
  # or more. curl's default backoff gives three retries only 7 s.
  RETRY = %w[--retry 12 --retry-delay 5 --retry-max-time 90].freeze

  module_function

  def download(file, to)
    sha = File.read(File.join(ROOT, "api-contract.pin"))[/\A\h{40}/]
    system("curl", "-fsSL", *RETRY, "--create-dirs", "-o", to,
           "https://raw.githubusercontent.com/poli-page/api-contract/#{sha}/#{file}", exception: true)
  end
end
