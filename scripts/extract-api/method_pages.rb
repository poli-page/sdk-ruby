# frozen_string_literal: true

require "json"

# Build one MDX page per public SDK method.
module MethodPages
  module_function

  HERE      = File.expand_path(__dir__)
  REPO_ROOT = File.expand_path("../..", HERE)
  EXAMPLES  = File.join(REPO_ROOT, "examples")

  def build(census)
    census.entries.map do |entry|
      example_path = File.join(EXAMPLES, entry.example)
      unless File.exist?(example_path)
        raise "extractor: missing example file #{example_path} for #{entry.display}"
      end

      meth = YARD::Registry.at(entry.yard_path)
      raise "extractor: YARD path not found: #{entry.yard_path}" if meth.nil?

      entry.check_params(meth.tags(:param).map(&:name))
      errors = census.error_rows(entry.name)
      [entry.slug, render_page(entry.display, meth, File.read(example_path), errors)]
    end
  end

  def render_page(display, meth, example, errors)
    description = format_yard_references(first_sentence(meth.docstring.to_s), as_code: false)
    description = "#{display} method." if description.empty?

    parameters = parameter_rows(meth)
    return_lines = return_lines_for(meth)

    parameters_block =
      if parameters.empty?
        ""
      else
        "\n## Parameters\n\n<ParamsTable params={#{JSON.generate(parameters)}} />\n"
      end

    returns_block =
      if return_lines.empty?
        ""
      else
        "\n## Returns\n\n#{return_lines.join("\n\n")}\n"
      end

    errors_block = "\n## Errors\n\n<ErrorTable errors={#{JSON.generate(errors)}} />\n"

    desc_line = escape_frontmatter(description)
    signature = render_signature(display, meth)
    lede      = first_paragraph(meth.docstring.to_s)
    lede      = description if lede.empty?

    <<~MDX
      ---
      title: #{quote_yaml(display)}
      description: #{quote_yaml(desc_line)}
      sidebar:
        label: #{quote_yaml(display)}
      ---

      import MethodSignature from '@preset/components/MethodSignature.astro';
      import ParamsTable from '@preset/components/ParamsTable.astro';
      import ErrorTable from '@preset/components/ErrorTable.astro';

      <MethodSignature lang="ruby" code={`#{signature}`} />

      #{format_yard_references(lede)}
      #{parameters_block}#{returns_block}#{errors_block}
      ## Example

      ```ruby
      #{example.rstrip}
      ```

      ## See also
      - [Errors](../../../production/errors/)
      - [Configuration](../../../concepts/configuration/)
    MDX
  end

  def parameter_rows(meth)
    # A splat documented with @option tags gets one row per option, in its place.
    options = meth.tags(:option).group_by(&:name)
    param_tags = meth.tags(:param).flat_map { |tag| options[tag.name]&.map(&:pair) || [tag] }
    return [] if param_tags.empty?

    # YARD's `meth.parameters` exposes the kwarg list as [["name:", default], …].
    # Required kwargs come back with a nil default (no source-level expression).
    # Optional kwargs come back with the source token as a string (e.g. "nil",
    # "60", "Internal::Constants::DEFAULT_TIMEOUT").
    defaults = {}
    Array(meth.parameters).each do |name, default|
      next unless name.to_s.end_with?(":")

      key = name.to_s.delete_suffix(":")
      defaults[key] = default
    end

    param_tags.map do |tag|
      name = tag.name.to_s.delete_prefix(":") # an option's name is `:width`
      types = Array(tag.types).join(", ")
      types = "Object" if types.empty?
      required = defaults.key?(name) && defaults[name].nil?
      default_str = defaults[name]

      row = {
        name: name,
        type: types,
        required: required,
        description: tag.text.to_s.strip.empty? ? "(no description)" : tag.text.to_s.strip
      }
      row[:default] = default_str if default_str && default_str != "nil"
      row
    end
  end

  def return_lines_for(meth)
    meth.tags(:return).map do |tag|
      types = Array(tag.types).map { |t| "`#{t}`" }.join(", ")
      desc = format_yard_references(tag.text.to_s.strip)
      desc.empty? ? types : "#{types} — #{desc}"
    end
  end

  def render_signature(display_name, meth)
    # A splat documented with @option tags shows its keywords, as parameter_rows does.
    options = meth.tags(:option).group_by(&:name)
    params = Array(meth.parameters).map do |name, default|
      key = name.to_s
      documented = key.start_with?("**") && options[key.delete_prefix("**")]
      if documented
        documented.map { |tag| "#{tag.pair.name.delete_prefix(':')}: nil" }
      elsif key.end_with?(":")
        default.nil? ? key : "#{key.delete_suffix(':')}: #{default}"
      else
        # positional
        default.nil? ? key : "#{key} = #{default}"
      end
    end
    "#{display_name}(#{params.join(', ')})"
  end

  # MDX treats an unescaped brace as JavaScript. Keep Markdown code spans
  # unchanged, and render YARD references as code (or plain text in metadata).
  def format_yard_references(text, as_code: true)
    text.gsub(/(`+)[^`]*\1|\{#?([A-Za-z_][\w.:#]*[!?=]?)\}/) do |match|
      reference = Regexp.last_match(2)
      if reference
        as_code ? "`#{reference}`" : reference
      else
        match
      end
    end
  end

  def first_sentence(doc)
    flat = doc.to_s.gsub(/\s+/, " ").strip
    return "" if flat.empty?

    # The dot of "e.g." or "i.e." ends no sentence.
    dot = flat.index(/(?<=\.)(?<!e\.g\.|i\.e\.)\s/)
    sentence = dot ? flat[0..dot] : flat
    sentence.strip
  end

  def first_paragraph(doc)
    para = doc.to_s.split(/\n\s*\n/, 2).first.to_s.strip
    para
  end

  def escape_frontmatter(str)
    flat = str.to_s.gsub(/\s+/, " ").strip
    flat.length > 150 ? flat[0, 147] + "..." : flat
  end

  # Wrap any value that contains YAML-sensitive characters (':', '#', '"', '[',
  # '{', etc.) in double quotes, escaping embedded quotes. Letters, digits, and
  # dot-separated identifiers pass through untouched so simple titles like
  # `client.render.pdf` stay readable.
  def quote_yaml(str)
    plain = str.to_s
    return plain if plain.match?(/\A[A-Za-z0-9_.\- ]+\z/)

    "\"#{plain.gsub('\\', '\\\\').gsub('"', '\\"')}\""
  end
end
