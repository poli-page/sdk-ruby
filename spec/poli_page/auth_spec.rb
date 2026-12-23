# frozen_string_literal: true

# client.auth.whoami, GET /v1/me (sdk-specification.md §7.9).
RSpec.describe PoliPage::Resources::Auth do
  let(:client) { PoliPage::Client.new(api_key: "pp_sandbox_abc", max_retries: 0) }

  let(:key_json) do
    { id: "key_1", name: "CI", prefix: "pp_sandbox", preview: "pp_sandbox_…abcd",
      createdAt: "2026-09-01T10:00:00.000Z", lastUsedAt: nil }
  end
  let(:org_json) { { id: "org_1", slug: "acme", name: "Acme", tier: "pro", lifecycleStatus: "active" } }

  def stub_me(body)
    stub_request(:get, "https://api.poli.page/v1/me").to_return(status: 200, body: JSON.generate(body))
  end

  {
    "a standard key" => [
      { keyType: "standard", role: nil, expiresAt: nil, projects: nil, serviceAccount: nil },
      { key_type: "standard", role: nil, expires_at: nil, projects: nil, service_account: nil }
    ],
    "a service key" => [
      { keyType: "service", role: "developer", expiresAt: "2027-01-01T00:00:00.000Z",
        projects: ["billing_eu"], serviceAccount: { id: "sa_1", name: "deploy" } },
      { key_type: "service", role: "developer", expires_at: "2027-01-01T00:00:00.000Z",
        projects: ["billing_eu"], service_account: PoliPage::IdentityServiceAccount.new(id: "sa_1", name: "deploy") }
    ]
  }.each do |label, (wire, expected)|
    it "GETs /v1/me and returns the Identity of #{label}" do
      stub = stub_me(auth: { mode: "api-key", environment: "sandbox", **wire }, key: key_json, org: org_json,
                     user: nil)

      identity = client.auth.whoami

      expect(stub).to have_been_requested
      expect(identity.auth.to_h).to eq(mode: "api-key", environment: "sandbox", **expected)
      expect(identity.key.to_h).to eq(id: "key_1", name: "CI", prefix: "pp_sandbox", preview: "pp_sandbox_…abcd",
                                      created_at: "2026-09-01T10:00:00.000Z", last_used_at: nil)
      expect(identity.org.to_h).to eq(id: "org_1", slug: "acme", name: "Acme", tier: "pro",
                                      lifecycle_status: "active")
    end
  end

  it "drops the API's user field and the fields it does not know, at every level" do
    stub_me(auth: { mode: "api-key", extra: 1, serviceAccount: { id: "sa_1", name: "deploy", extra: 1 } },
            key: key_json.merge(secret: "x"), org: org_json.merge(extra: 1), user: { id: "u1" }, extra: 1)

    identity = client.auth.whoami

    expect(identity.to_h.keys).to eq(%i[auth key org])
    expect(identity.auth.service_account.to_h).to eq(id: "sa_1", name: "deploy")
    expect(identity.key.to_h).not_to have_key(:secret)
    expect(identity.org.to_h).not_to have_key(:extra)
  end
end
