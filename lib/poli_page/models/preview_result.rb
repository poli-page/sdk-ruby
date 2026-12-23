# frozen_string_literal: true

module PoliPage
  # Return value of `client.render.preview`: the preview HTML of a published
  # template for one input, with `page_count` read from the
  # `X-Document-Page-Count` response header. Nothing is stored or billed.
  PreviewResult = Data.define(:html, :page_count)
end
