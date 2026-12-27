# frozen_string_literal: true

# Conformance with the Poli Page API contract (https://github.com/poli-page/api-contract).
#
# CI copies the pinned `contract.json` with the `poli-page/api-contract` action
# and sets `POLI_CONTRACT` to its path. Every `kind: "sdk"` case runs against a
# local HTTP server (spec/support/mock_http_server.rb, real sockets, WebMock
# off) that answers the case's `responses` in order and records each request;
# the example then compares the recorded requests, the `on_request` /
# `on_retry` events and the normalized result with the case's `expect`.
# Timing is checked as lower bounds: the gap between requests on the server's
# clock, and `expect.minCallMs` on the harness's own monotonic clock.
#
# Every case has to pass: there is no skip list, and the last example compares
# the passed ids with the contract's sdk ids, minus the `requires:
# "cancellation"` cases `policy.cancellationSdks` does not give this SDK.
#
# The census (spec/support/census.rb) compares the SDK that surface.map
# describes with the contract's methods, params and error codes: nothing
# missing and nothing extra.
#
# Locally: `POLI_CONTRACT=/path/to/contract.json bundle exec rspec`. Without it
# the run fails. The census also needs Python 3.9+, curl and the network.

require_relative "../support/census"
require_relative "../support/contract_harness"

RSpec.describe PoliPage::Client do
  describe "API contract" do
    around { |example| PoliPageSpec::RealNetwork.around(example) }

    if PoliPageContract.suite.nil?
      it "needs POLI_CONTRACT" do
        expect(PoliPageContract.suite).not_to be_nil,
                                              "POLI_CONTRACT is not set: set it to the path of the contract.json " \
                                              "that api-contract.pin names"
      end
    else
      it_behaves_like "the API contract file"

      describe "census" do
        it "finds no method, param or error code missing from this SDK or extra in it" do
          expect(PoliPageCensus.problems).to eq([])
        end

        it "fails on a public method the contract does not have" do
          problems = PoliPageCensus.problems do |sdk|
            render = File.join(sdk, "lib/poli_page/render.rb")
            File.write(render, File.read(render).sub("class Render\n", "class Render\n      def fake_method; end\n"))
          end
          expect(problems).to eq(["Render: extra method render.fake_method"])
        end
      end

      describe "cases", order: :defined do
        it_behaves_like "the API contract cases"
      end
    end
  end
end
