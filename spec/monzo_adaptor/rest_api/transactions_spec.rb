# frozen_string_literal: true

require "monzo_adaptor/rest_api"
require "monzo_adaptor/test_helpers/rest_api"

RSpec.describe MonzoAdaptor::RestApi::Transactions do
  include MonzoAdaptor::TestHelpers::RestApi

  let(:endpoint) { "https://api.test.monzo.com" }
  let(:api_client) { MonzoAdaptor::RestApi.new(endpoint, bearer_token: "access_token") }
  let(:transaction_id) { "tx_00008zIcpb1TB4yeIFXMzx" }

  describe "#get_transaction" do
    it "returns the transaction by its id" do
      stub_get_transaction(transaction_id)
      expect(api_client.get_transaction(transaction_id).parsed_content["transaction"]).to include(
        "id" => transaction_id,
        "amount" => -510
      )
    end

    it "expands the given fields" do
      stub_get_transaction(transaction_id, expand: ["merchant"])
      api_client.get_transaction(transaction_id, expand: ["merchant"])

      expect(WebMock).to have_requested(:get, "#{endpoint}/transactions/#{transaction_id}?expand[]=merchant")
    end
  end

  describe "#get_transactions" do
    let(:account_id) { "acc_00009237aqC8c5umZmrRdh" }

    it "returns the transactions on the given account" do
      stub_get_transactions(account_id)
      transactions = api_client.get_transactions(account_id).parsed_content["transactions"]

      expect(transactions.map { |t| t["id"] }).to eq(%w[tx_00008zIcpb1TB4yeIFXMzx tx_00008zL2INM3xZ41THuRF3])
    end

    it "supports since/before/limit pagination params" do
      stub_get_transactions(account_id)
      api_client.get_transactions(account_id, since: "2020-01-01T00:00:00Z", before: "2020-02-01T00:00:00Z", limit: 50)

      expect(WebMock).to have_requested(:get, "#{endpoint}/transactions")
        .with(query: { "account_id" => account_id, "since" => "2020-01-01T00:00:00Z",
                       "before" => "2020-02-01T00:00:00Z", "limit" => "50" })
    end
  end

  describe "#get_transactions with expand" do
    let(:account_id) { "acc_00009237aqC8c5umZmrRdh" }

    it "expands the given fields on every transaction" do
      stub_get_transactions(account_id)
      api_client.get_transactions(account_id, expand: ["merchant"])

      expect(WebMock).to have_requested(:get, "#{endpoint}/transactions?account_id=#{account_id}&expand[]=merchant")
    end
  end

  describe "#each_transaction" do
    let(:account_id) { "acc_00009237aqC8c5umZmrRdh" }

    def transactions(*ids)
      ids.map { |id| { "id" => id } }
    end

    it "yields every transaction across pages, in order" do
      stub_each_transaction(account_id, page_size: 2,
                                        pages: [transactions("tx_1", "tx_2"), transactions("tx_3", "tx_4"),
                                                transactions("tx_5")])

      ids = api_client.each_transaction(account_id, page_size: 2).map { |transaction| transaction["id"] }

      expect(ids).to eq(%w[tx_1 tx_2 tx_3 tx_4 tx_5])
    end

    it "asks for each page after the last transaction of the one before" do
      stub_each_transaction(account_id, page_size: 2, pages: [transactions("tx_1", "tx_2"), transactions("tx_3")])

      api_client.each_transaction(account_id, page_size: 2).to_a

      expect(WebMock).to have_requested(:get, "#{endpoint}/transactions")
        .with(query: { "account_id" => account_id, "since" => "tx_2", "limit" => "2" })
    end

    it "stops after a page shorter than the page size" do
      stub_each_transaction(account_id, page_size: 2, pages: [transactions("tx_1", "tx_2"), transactions("tx_3")])

      api_client.each_transaction(account_id, page_size: 2).to_a

      expect(WebMock).to have_requested(:get, /transactions/).twice
    end

    it "checks for more after a full page, and stops at an empty one" do
      stub_each_transaction(account_id, page_size: 2, pages: [transactions("tx_1", "tx_2")])

      expect(api_client.each_transaction(account_id, page_size: 2).count).to eq(2)
      expect(WebMock).to have_requested(:get, "#{endpoint}/transactions")
        .with(query: { "account_id" => account_id, "since" => "tx_2", "limit" => "2" })
    end

    it "starts from since and keeps before on every page" do
      stub_each_transaction(account_id, page_size: 1, since: "2020-01-01T00:00:00Z", before: "2020-02-01T00:00:00Z",
                                        pages: [transactions("tx_1"), transactions])

      api_client.each_transaction(account_id, since: "2020-01-01T00:00:00Z", before: "2020-02-01T00:00:00Z",
                                              page_size: 1).to_a

      expect(WebMock).to have_requested(:get, "#{endpoint}/transactions")
        .with(query: { "account_id" => account_id, "since" => "tx_1", "before" => "2020-02-01T00:00:00Z",
                       "limit" => "1" })
    end

    it "asks for Monzo's largest page, 100, by default" do
      stub_each_transaction(account_id, pages: [transactions("tx_1")])

      api_client.each_transaction(account_id).to_a

      expect(WebMock).to have_requested(:get, "#{endpoint}/transactions")
        .with(query: { "account_id" => account_id, "limit" => "100" })
    end

    it "expands the given fields on every page" do
      stub_each_transaction(account_id, page_size: 1, expand: ["merchant"], pages: [transactions("tx_1"), transactions])

      expect(api_client.each_transaction(account_id, page_size: 1, expand: ["merchant"]).count).to eq(1)
      first_page = "#{endpoint}/transactions?account_id=#{account_id}&expand[]=merchant&limit=1"
      expect(WebMock).to have_requested(:get, first_page)
      expect(WebMock).to have_requested(:get, "#{first_page}&since=tx_1")
    end

    it "keeps expand when used as an Enumerator" do
      stub_each_transaction(account_id, page_size: 1, expand: ["merchant"], pages: [transactions("tx_1"), transactions])

      expect(api_client.each_transaction(account_id, page_size: 1, expand: ["merchant"]).first(1).size).to eq(1)
    end

    it "returns an Enumerator that fetches pages only as they are needed" do
      stub_each_transaction(account_id, page_size: 2, pages: [transactions("tx_1", "tx_2"), transactions("tx_3")])

      expect(api_client.each_transaction(account_id, page_size: 2).first(2).map { |t| t["id"] }).to eq(%w[tx_1 tx_2])
      expect(WebMock).to have_requested(:get, /transactions/).once
    end
  end

  describe "#annotate_transaction" do
    it "sets metadata keys on a transaction, form-encoding the request" do
      stub_annotate_transaction(transaction_id)
      response = api_client.annotate_transaction(transaction_id, metadata: { "foo" => "bar" })

      expect(response.parsed_content["transaction"]).to include("id" => "tx_00008zL2INM3xZ41THuRF3")
      expect(WebMock).to have_requested(:patch, "#{endpoint}/transactions/#{transaction_id}")
        .with(
          body: { "metadata" => { "foo" => "bar" } },
          headers: { "Content-Type" => "application/x-www-form-urlencoded" }
        )
    end
  end
end
