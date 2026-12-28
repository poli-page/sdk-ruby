# frozen_string_literal: true

require "fileutils"
require "tmpdir"

require_relative "support/signatures"

RSpec.describe PoliPageSignatures do
  let(:sig_dir) { File.expand_path("../sig", __dir__) }

  it "finds no difference between sig/ and lib/" do
    expect(described_class.new(sig_dir).differences).to eq([])
  end

  it "types the descriptor fields the API may send as null as optional" do
    signatures = described_class.new(sig_dir)

    types = %i[project_slug template_id].map { |f| signatures.return_type("PoliPage::DocumentDescriptor", f) }

    expect(types).to eq(%w[::String? ::String?])
  end

  # An RSpec stub would add a singleton method, so the method is redefined and put back.
  it "reports the keywords a forwarding method declares of its own" do
    documents = PoliPage::Resources::Documents
    original = documents.instance_method(:thumbnails)
    begin
      documents.remove_method(:thumbnails)
      documents.define_method(:thumbnails) { |id, extra: nil, **options| [id, extra, options] }

      expect(described_class.new(sig_dir).differences)
        .to include(a_string_matching(/keywords of PoliPage::Resources::Documents#thumbnails: .*\?extra/))
    ensure
      documents.remove_method(:thumbnails)
      documents.define_method(:thumbnails, original)
    end
  end

  # Each case edits one line of a copy of sig/ and names what the comparison must report.
  [
    ["a renamed keyword", "render.rbs", "?locale: String?", "?lang: String?",
     /keywords of PoliPage::Resources::Render#document: .*\?locale.*\?lang/],
    ["a renamed keyword of a forwarded splat", "documents.rbs", "?width:", "?size:",
     /keywords of PoliPage::Resources::Documents#thumbnails/],
    ["a renamed keyword of a Data constructor", "models.rbs", "?locale: String?", "?lang: String?",
     /keywords of PoliPage::RenderInput\.new/],
    ["a required keyword made optional", "render.rbs", "(project: String", "(?project: String",
     /keywords of PoliPage::Resources::Render#document/],
    ["an optional keyword made required", "client.rbs", "?base_url:", "base_url:",
     /keywords of PoliPage::Client#initialize/],
    ["a missing method", "auth.rbs", "def whoami: () -> PoliPage::Identity", "",
     /method PoliPage::Resources::Auth#whoami is in lib/],
    ["a missing attribute", "models.rbs", "attr_reader jws: String", "",
     /method PoliPage::DocumentProofResult#jws is in lib/],
    ["an extra method", "auth.rbs", "def whoami:", "def ping: () -> nil\n      def whoami:",
     /method PoliPage::Resources::Auth#ping is in sig/],
    ["a missing error code", "errors.rbs", "IO_ERROR: String", "",
     /constant PoliPage::ErrorCodes::IO_ERROR is in lib/],
    ["an extra error code", "errors.rbs", "IO_ERROR: String", "IO_ERROR: String\n    TEAPOT: String",
     /constant PoliPage::ErrorCodes::TEAPOT is in sig/],
    ["an extra class", "errors.rbs", "class GoneError < Error", "class TeapotError\nend\nclass GoneError < Error",
     /module PoliPage::TeapotError is in sig/]
  ].each do |change, file, from, to, reported|
    it "reports #{change}" do
      Dir.mktmpdir do |dir|
        FileUtils.cp_r(sig_dir, dir)
        path = File.join(dir, "sig", "poli_page", file)
        source = File.read(path)
        expect(source).to include(from)
        File.write(path, source.sub(from) { to })

        expect(described_class.new(File.join(dir, "sig")).differences).to include(a_string_matching(reported))
      end
    end
  end
end
