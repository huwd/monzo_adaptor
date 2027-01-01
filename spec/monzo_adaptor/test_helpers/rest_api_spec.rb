# frozen_string_literal: true

require "monzo_adaptor/rest_api"
require "monzo_adaptor/test_helpers/rest_api"

RSpec.describe MonzoAdaptor::TestHelpers::RestApi do
  include described_class

  let(:endpoint) { "https://api.test.monzo.com" }
  let(:api_client) { MonzoAdaptor::RestApi.new(endpoint, bearer_token: "access_token") }

  describe "#stub_rest_api_request" do
    it "matches requests against the given :with criteria" do
      stub_rest_api_request(:get, "/ping/whoami", with: { headers: { "Authorization" => "Bearer access_token" } })

      expect(api_client.whoami.parsed_content).to eq({})
    end

    it "returns a plain String response body as-is, without JSON-encoding it" do
      stub_rest_api_request(:get, "/ping/whoami", response_body: "pong")

      expect(api_client.whoami.raw_response_body).to eq("pong")
    end
  end

  describe "#stub_each_transaction" do
    it "refuses a keyword each_transaction does not take" do
      expect { stub_each_transaction("acc_1", pages: [], sinse: "tx_1") }
        .to raise_error(ArgumentError, "unknown keywords: sinse")
    end

    it "matches each_transaction's requests when it expands fields" do
      stub_each_transaction("acc_1", pages: [[{ "id" => "tx_1" }]], expand: [:merchant])

      expect(api_client.each_transaction("acc_1", expand: ["merchant"]).map { |t| t["id"] }).to eq(["tx_1"])
    end
  end
end
