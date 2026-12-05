# frozen_string_literal: true

module PoliPage
  # A document whose PDF has the hash given to `client.documents.verify`
  # (sdk-specification.md §7.8). `state` is an open set (`available`,
  # `deleted` or `expired` today), returned as the API sent it.
  IntegrityMatch = Data.define(
    :document_id,
    :project_slug,   # nullable
    :template_slug,  # nullable
    :environment,    # any environment name
    :created_at,     # ISO 8601 String, not parsed
    :state           # open set; not validated
  )

  # What `client.documents.verify` returns: the matching documents of the
  # key's scope, newest first. No match is an empty list.
  VerifyResult = Data.define(:matches)

  class << VerifyResult
    # Build a result from a parsed `POST /v1/integrity/verify` body. Fields
    # this SDK does not know are dropped.
    #
    # @api private
    # @param parsed [Hash{Symbol=>Object}] snake_case-symbol-keyed body
    # @return [PoliPage::VerifyResult]
    def from_wire(parsed)
      matches = parsed.fetch(:matches).map do |match|
        IntegrityMatch.new(**IntegrityMatch.members.to_h { |name| [name, match[name]] })
      end
      new(matches: matches)
    end
  end
end
