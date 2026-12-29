# frozen_string_literal: true

# Build `reference/client.mdx` — the `PoliPage::Client` overview.
module ClientPage
  module_function

  def build(census)
    cls  = YARD::Registry.at("PoliPage::Client")
    lede =
      if cls && !cls.docstring.empty?
        first_paragraph(cls.docstring.to_s)
      else
        "The Poli Page client — the single entry point to the Ruby SDK."
      end

    methods = census.entries.map { |entry| "- [`#{entry.display}`](../methods/#{entry.slug}/)" }

    <<~MDX
      ---
      title: Client
      description: The PoliPage::Client class — the only entry point to the Ruby SDK.
      ---

      import MethodSignature from '@preset/components/MethodSignature.astro';

      <MethodSignature lang="ruby" code={`#{signature}`} />

      #{lede}

      ## Constructor

      The constructor takes a required `api_key:` plus a set of optional keyword arguments — see [Configuration](../../concepts/configuration/) for every field, or [`PoliPage::Client`](../types/) for the typed reference. The same client is safe to share across threads; build one at boot and reuse it.

      ## Methods

      `client.render` renders PDFs (in memory, streaming, or as a stored document) and previews; `client.documents` fetches, previews, thumbnails, deletes, proves and verifies stored documents; `client.auth` tells who the key is. `client.render_to_file` is defined directly on `PoliPage::Client`.

      #{methods.join("\n")}

      ## See also
      - [Types](../types/)
      - [Errors](../errors/)
      - [Runtime support](../runtime-support/)
    MDX
  end

  # `PoliPage::Client.new(…)` with the keywords and defaults `#initialize` declares.
  def signature
    params = YARD::Registry.at("PoliPage::Client#initialize").parameters.map do |keyword, default|
      # A default is a literal or one of the SDK's constants.
      constant = default && YARD::Registry.resolve(YARD::Registry.at("PoliPage::Client"), default)
      [keyword, constant ? constant.value.sub(/\s*#.*/, "") : default].compact.join(" ")
    end
    "PoliPage::Client.new(#{params.join(', ')})"
  end

  def first_paragraph(doc)
    para = doc.to_s.split(/\n\s*\n/, 2).first.to_s.strip
    para.empty? ? "The Poli Page Ruby SDK client." : para
  end
end
