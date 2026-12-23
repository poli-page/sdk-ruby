# frozen_string_literal: true

require_relative "models/identity"

module PoliPage
  module Resources
    # `client.auth` namespace.
    class Auth
      def initialize(client)
        @client = client
      end

      # GET /v1/me - who the client's key is, and in which organization and
      # environment. It is how a caller tells a `standard` key from a
      # `service` key, and how a key restricted to some projects learns their
      # slugs.
      #
      # @return [PoliPage::Identity] `{ auth:, key:, org: }`
      # @raise  [PoliPage::AuthenticationError] on 401 (e.g. `INVALID_API_KEY`, `API_KEY_EXPIRED`)
      #
      # @example
      #   identity = client.auth.whoami
      #   puts "#{identity.org.name} / #{identity.auth.environment} (#{identity.auth.key_type} key)"
      def whoami
        PoliPage::Identity.from_wire(@client.execute_get(Internal::Constants::PATH_ME))
      end
    end
  end
end
