# frozen_string_literal: true

require "fileutils"
require "open3"
require "tmpdir"

# The contract repository's census (`census/census.py`), which compares the SDK
# that surface.map describes with the contract, both ways: methods, params and
# error codes. It is downloaded from the commit api-contract.pin names and given
# its grammars in a virtualenv, once per process, under the system temp
# directory. Needs Python 3.9+, curl and the network.
module PoliPageCensus
  ROOT = File.expand_path("../..", __dir__)

  # What the census of a Ruby SDK reads of `census/`.
  FILES = %w[census.py requirements.txt queries/ruby.scm].freeze

  # Outlasts a short outage of the download host: a try every 5 s for a minute
  # or more. curl's default backoff gives three retries only 7 s.
  RETRY = %w[--retry 12 --retry-delay 5 --retry-max-time 90].freeze

  module_function

  # The differences, one line each, between the contract at POLI_CONTRACT and a
  # copy of surface.map and lib/. A block may change the copy first.
  def problems
    census = installed
    Dir.mktmpdir("poli-page-census-") do |sdk|
      FileUtils.cp_r([File.join(ROOT, "surface.map"), File.join(ROOT, "lib")], sdk)
      yield sdk if block_given?
      run(census, sdk)
    end
  end

  # `census.py` in the directory holding surface.map.
  def run(census, sdk)
    output, errors, status = Open3.capture3(
      { "POLI_CONTRACT" => File.expand_path(ENV.fetch("POLI_CONTRACT")) },
      venv_python(census), File.join(census, "census.py"), chdir: sdk
    )
    # A crash or an unknown contract format exits non-zero and lists nothing.
    raise "census.py failed: #{errors}" unless status.success? || !output.empty?

    output.lines(chomp: true)
  end

  # The directory holding the pinned census and its virtualenv.
  def installed
    @installed ||= Dir.mktmpdir("poli-page-census-").tap do |census|
      at_exit { FileUtils.remove_entry(census) }
      download(census)
      system(Gem.win_platform? ? "python" : "python3", "-m", "venv", File.join(census, "venv"), exception: true)
      system(venv_python(census), "-m", "pip", "install", "--quiet", "--disable-pip-version-check",
             "--require-hashes", "-r", File.join(census, "requirements.txt"), exception: true)
    end
  end

  def download(census)
    sha = File.read(File.join(ROOT, "api-contract.pin"))[/\A\h{40}/]
    FILES.each do |file|
      system("curl", "-fsSL", *RETRY, "--create-dirs", "-o", File.join(census, file),
             "https://raw.githubusercontent.com/poli-page/api-contract/#{sha}/census/#{file}", exception: true)
    end
  end

  def venv_python(census)
    File.join(census, "venv", Gem.win_platform? ? "Scripts/python.exe" : "bin/python")
  end
end
