# frozen_string_literal: true

require "monzo_adaptor/test_helpers/rest_api"

RSpec.describe MonzoAdaptor::Webhook do
  include MonzoAdaptor::TestHelpers::RestApi

  describe ".parse" do
    it "returns the event's type and data from Monzo's documented example" do
      event = described_class.parse(transaction_created_webhook_body)

      expect(event).to include(
        "type" => "transaction.created",
        "data" => hash_including("id" => "tx_00008zjky19HyFLAzlUk7t", "amount" => -350)
      )
    end

    it "gives data that the typed Transaction resource can wrap" do
      event = described_class.parse(transaction_created_webhook_body)

      expect(MonzoAdaptor::Resources::Transaction.from_hash(event["data"]).id).to eq("tx_00008zjky19HyFLAzlUk7t")
    end

    it "raises InvalidPayload for a body that is not JSON" do
      expect { described_class.parse("not json") }
        .to raise_error(described_class::InvalidPayload, "Monzo webhook body is not JSON")
    end

    it "raises InvalidPayload for JSON that is not an object" do
      expect { described_class.parse("[]") }
        .to raise_error(described_class::InvalidPayload, "Monzo webhook body has no string type and object data")
    end

    it "raises InvalidPayload without a string type" do
      expect { described_class.parse({ data: {} }.to_json) }
        .to raise_error(described_class::InvalidPayload, /no string type/)
    end

    it "raises InvalidPayload when the type is not a string" do
      expect { described_class.parse({ type: 1, data: {} }.to_json) }
        .to raise_error(described_class::InvalidPayload, /no string type/)
    end

    it "raises InvalidPayload without data" do
      expect { described_class.parse({ type: "transaction.created" }.to_json) }
        .to raise_error(described_class::InvalidPayload, /object data/)
    end

    it "raises InvalidPayload when the data is not an object" do
      expect { described_class.parse({ type: "transaction.created", data: "tx_1" }.to_json) }
        .to raise_error(described_class::InvalidPayload, /object data/)
    end

    it "is a MonzoAdaptor::Error, so one rescue can catch every error the gem raises" do
      expect(described_class::InvalidPayload.ancestors).to include(MonzoAdaptor::Error)
    end
  end

  describe "#transaction_created_webhook_body" do
    it "uses the given transaction as the event's data" do
      body = transaction_created_webhook_body(data: { "id" => "tx_custom" })

      expect(JSON.parse(body)).to eq("type" => "transaction.created", "data" => { "id" => "tx_custom" })
    end
  end
end
