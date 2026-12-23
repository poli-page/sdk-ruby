# frozen_string_literal: true

module PoliPage
  # The service account that owns a `service` key.
  IdentityServiceAccount = Data.define(:id, :name)

  # How the client's key authenticates (sdk-specification.md §7.9). `key_type`
  # and `environment` come back as the API sent them, never validated.
  IdentityAuth = Data.define(
    :mode,             # `api-key`
    :key_type,         # `standard` or `service`
    :environment,      # name of the key's environment
    :role,             # the service account's role; nil for a `standard` key
    :expires_at,       # ISO 8601 String; nil when the key never expires
    :projects,         # slugs the key is restricted to; nil when it reaches every project
    :service_account   # IdentityServiceAccount; nil for a personal key
  )

  # The key itself, never its secret. `last_used_at` is nil before its first use.
  IdentityKey = Data.define(:id, :name, :prefix, :preview, :created_at, :last_used_at)

  # The key's organization.
  IdentityOrg = Data.define(:id, :slug, :name, :tier, :lifecycle_status)

  # What `client.auth.whoami` returns: who the client's key is, and in which
  # organization and environment.
  Identity = Data.define(:auth, :key, :org)

  class << Identity
    # Build an identity from a parsed `GET /v1/me` body. The API's `user`
    # field (always null for a key) and the fields this SDK does not know are
    # dropped, at every level; a nullable field the API leaves out is nil.
    #
    # @api private
    # @param parsed [Hash{Symbol=>Object}] snake_case-symbol-keyed body
    # @return [PoliPage::Identity]
    def from_wire(parsed)
      auth = parsed.fetch(:auth)
      account = auth[:service_account]
      service_account = account && IdentityServiceAccount.new(**pick(IdentityServiceAccount, account))
      new(auth: IdentityAuth.new(**pick(IdentityAuth, auth), service_account: service_account),
          key: IdentityKey.new(**pick(IdentityKey, parsed.fetch(:key))),
          org: IdentityOrg.new(**pick(IdentityOrg, parsed.fetch(:org))))
    end

    private

    # The members of `type` read from `hash`, an absent one as nil.
    def pick(type, hash)
      type.members.to_h { |name| [name, hash[name]] }
    end
  end
end
