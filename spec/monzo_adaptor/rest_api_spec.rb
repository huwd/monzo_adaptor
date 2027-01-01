# frozen_string_literal: true

require "monzo_adaptor/rest_api"

RSpec.describe MonzoAdaptor::RestApi do
  let(:endpoint) { "https://api.test.monzo.com" }
  let(:api_client) { described_class.new(endpoint) }

  describe "User-Agent" do
    let(:product) { "monzo_adaptor/#{MonzoAdaptor::VERSION}" }

    it "names monzo_adaptor after the application and before api_adaptor" do
      expect(described_class.user_agent_products).to eq([product])
    end

    it "sends it on JSON requests" do
      user_agent = %r{\AMonzoSpecs/1\.0 \(specs@example\.com\) #{Regexp.escape(product)} api_adaptor/}
      stub = stub_request(:get, "#{endpoint}/ping/whoami")
             .with(headers: { "User-Agent" => user_agent })
             .to_return(status: 200, body: "{}")

      api_client.get_json("#{endpoint}/ping/whoami")

      expect(stub).to have_been_requested
    end
  end

  describe "request URLs" do
    before { stub_request(:any, %r{\Ahttps://api\.test\.monzo\.com/}).to_return(body: "{}") }

    it "escapes an ID in the path, so it cannot reach another resource" do
      api_client.delete_webhook("../accounts/acc 1")

      expect(a_request(:delete, "#{endpoint}/webhooks/..%2Faccounts%2Facc%201")).to have_been_made
    end

    [".", "..", ""].each do |id|
      it "refuses an ID of #{id.inspect}, which would change the path" do
        expect { api_client.delete_webhook(id) }
          .to raise_error(ArgumentError, "#{id.inspect} is not a valid path segment")
        expect(a_request(:any, %r{\Ahttps://api\.test\.monzo\.com/})).not_to have_been_made
      end
    end

    it "refuses \"..\" given as a Symbol, as it would as a String" do
      expect { api_client.delete_webhook(:"..") }.to raise_error(ArgumentError, '".." is not a valid path segment')
    end

    it "accepts an ID that is not a String" do
      api_client.delete_webhook(42)

      expect(a_request(:delete, "#{endpoint}/webhooks/42")).to have_been_made
    end

    it "form-encodes query values and leaves out nil ones" do
      api_client.get_transactions("acc 1&x", since: nil, limit: 5)

      expect(a_request(:get, "#{endpoint}/transactions?account_id=acc+1%26x&limit=5")).to have_been_made
    end

    it "repeats a key for each value of an Array" do
      api_client.get_transaction("tx_1", expand: %w[merchant other])

      expect(a_request(:get, "#{endpoint}/transactions/tx_1?expand%5B%5D=merchant&expand%5B%5D=other"))
        .to have_been_made
    end

    # WebMock normalises away an empty "?", so this checks the URL itself,
    # which is also what api_adaptor logs.
    it "adds no query string when there are no values" do
      expect(api_client.send(:api_url, "/transactions/%s", "tx_1", query: { "expand[]" => [], limit: nil }))
        .to eq("#{endpoint}/transactions/tx_1")
    end
  end

  describe "error translation" do
    it "raises MonzoAdaptor::InsufficientPermissionsError on a 403 response" do
      stub_request(:get, "#{endpoint}/whoami")
        .to_return(status: 403, body: { code: "forbidden.verification_required", message: "nope" }.to_json)

      expect { api_client.get_json("#{endpoint}/whoami") }
        .to raise_error(MonzoAdaptor::InsufficientPermissionsError) do |error|
          expect(error.monzo_code).to eq("forbidden.verification_required")
        end
    end

    it "raises MonzoAdaptor::RateLimitError on a 429 response" do
      stub_request(:get, "#{endpoint}/whoami")
        .to_return(status: 429, body: { code: "too_many_requests", message: "slow down" }.to_json)

      expect { api_client.get_json("#{endpoint}/whoami") }
        .to raise_error(MonzoAdaptor::RateLimitError) do |error|
          expect(error.monzo_code).to eq("too_many_requests")
        end
    end

    it "keeps the status, message, details and body when it translates" do
      body = { code: "too_many_requests", message: "slow down" }.to_json
      stub_request(:get, "#{endpoint}/whoami").to_return(status: 429, body: body)

      expect { api_client.get_json("#{endpoint}/whoami") }.to raise_error(MonzoAdaptor::RateLimitError) do |error|
        expect(error.code).to eq(429)
        expect(error.message).to eq("URL: #{endpoint}/whoami\nResponse body:\n#{body}")
        expect(error.error_details).to eq("code" => "too_many_requests", "message" => "slow down")
        expect(error.http_body).to eq(body)
      end
    end

    it "leaves other HTTP errors untranslated" do
      stub_request(:get, "#{endpoint}/whoami").to_return(status: 404, body: "{}")

      expect { api_client.get_json("#{endpoint}/whoami") }.to raise_error(ApiAdaptor::HTTPNotFound)
    end
  end

  describe "#patch_form" do
    it "sends a form-encoded PATCH and returns a Response-like object" do
      stub_request(:patch, "#{endpoint}/transactions/tx_123")
        .with(body: { "metadata" => { "foo" => "bar" } },
              headers: { "Content-Type" => "application/x-www-form-urlencoded" })
        .to_return(status: 200, body: { transaction: { id: "tx_123" } }.to_json)

      response = api_client.send(:patch_form, "#{endpoint}/transactions/tx_123", "metadata[foo]": "bar")

      expect(response.parsed_content).to eq("transaction" => { "id" => "tx_123" })
    end
  end

  # Described by name rather than "#put_form", so mutant runs these against
  # every RestApi method, including the private form_request they share.
  describe "form requests" do
    it "sends a form-encoded PUT and returns a Response-like object" do
      stub_request(:put, "#{endpoint}/pots/pot_123/deposit")
        .with(body: { "amount" => "100" }, headers: { "Content-Type" => "application/x-www-form-urlencoded" })
        .to_return(status: 200, body: { id: "pot_123", balance: 100 }.to_json)

      response = api_client.send(:put_form, "#{endpoint}/pots/pot_123/deposit", amount: 100)

      expect(response.parsed_content).to eq("id" => "pot_123", "balance" => 100)
    end

    it "sends a form-encoded POST and returns a Response-like object" do
      stub_request(:post, "#{endpoint}/feed")
        .with(body: { "type" => "basic" }, headers: { "Content-Type" => "application/x-www-form-urlencoded" })
        .to_return(status: 200, body: "{}")

      response = api_client.send(:post_form, "#{endpoint}/feed", type: "basic")

      expect(response.parsed_content).to eq({})
    end

    context "with a bearer token" do
      let(:api_client) { described_class.new(endpoint, bearer_token: "access_token") }

      it "sends the token, as the JSON requests do" do
        stub = stub_request(:put, "#{endpoint}/pots/pot_123/deposit")
               .with(headers: { "Authorization" => "Bearer access_token" })
               .to_return(status: 200, body: "{}")

        api_client.send(:put_form, "#{endpoint}/pots/pot_123/deposit", amount: 100)

        expect(stub).to have_been_requested
      end
    end

    it "sends no Authorization header without a bearer token" do
      stub_request(:post, "#{endpoint}/feed").to_return(status: 200, body: "{}")

      api_client.send(:post_form, "#{endpoint}/feed", type: "basic")

      expect(a_request(:post, "#{endpoint}/feed").with { |req| !req.headers.key?("Authorization") }).to have_been_made
    end

    it "sends the same Accept and User-Agent headers as the JSON requests" do
      stub = stub_request(:post, "#{endpoint}/feed")
             .with(headers: ApiAdaptor::JsonClient.default_request_headers(described_class.user_agent_products))
             .to_return(status: 200, body: "{}")

      api_client.send(:post_form, "#{endpoint}/feed", type: "basic")

      expect(stub).to have_been_requested
    end

    it "times out like the JSON requests" do
      stub_request(:post, "#{endpoint}/feed").to_timeout

      expect { api_client.send(:post_form, "#{endpoint}/feed", type: "basic") }
        .to raise_error(ApiAdaptor::TimedOutException, "Timed out connecting to server")
    end

    it "waits as long as the JSON requests by default" do
      stub_request(:post, "#{endpoint}/feed").to_return(body: "{}")
      allow(RestClient::Request).to receive(:execute).and_call_original

      api_client.send(:post_form, "#{endpoint}/feed", type: "basic")

      expect(RestClient::Request).to have_received(:execute)
        .with(hash_including(timeout: ApiAdaptor::JsonClient::DEFAULT_TIMEOUT_IN_SECONDS,
                             open_timeout: ApiAdaptor::JsonClient::DEFAULT_TIMEOUT_IN_SECONDS))
    end

    it "uses the client's timeout option" do
      stub_request(:post, "#{endpoint}/feed").to_return(body: "{}")
      allow(RestClient::Request).to receive(:execute).and_call_original

      described_class.new(endpoint, timeout: 10).send(:post_form, "#{endpoint}/feed", type: "basic")

      expect(RestClient::Request).to have_received(:execute).with(hash_including(timeout: 10, open_timeout: 10))
    end

    it "translates 403s from form requests the same way as JSON requests" do
      stub_request(:put, "#{endpoint}/pots/pot_123/deposit")
        .to_return(status: 403, body: { code: "forbidden.verification_required", message: "nope" }.to_json)

      expect { api_client.send(:put_form, "#{endpoint}/pots/pot_123/deposit", amount: 100) }
        .to raise_error(MonzoAdaptor::InsufficientPermissionsError)
    end

    it "carries the URL, status, body and Monzo's details on the error" do
      body = { code: "forbidden.verification_required", message: "nope" }.to_json
      stub_request(:put, "#{endpoint}/pots/pot_123/deposit").to_return(status: 403, body: body)

      expect { api_client.send(:put_form, "#{endpoint}/pots/pot_123/deposit", amount: 100) }
        .to raise_error(MonzoAdaptor::InsufficientPermissionsError) do |error|
          expect(error.code).to eq(403)
          expect(error.message).to eq("URL: #{endpoint}/pots/pot_123/deposit\nResponse body:\n#{body}")
          expect(error.error_details).to eq("code" => "forbidden.verification_required", "message" => "nope")
          expect(error.http_body).to eq(body)
        end
    end

    it "raises the generic ApiAdaptor HTTP error for other statuses" do
      stub_request(:put, "#{endpoint}/pots/pot_123/deposit").to_return(status: 404, body: "{}")

      expect { api_client.send(:put_form, "#{endpoint}/pots/pot_123/deposit", amount: 100) }
        .to raise_error(ApiAdaptor::HTTPNotFound)
    end

    it "is nil-safe when the error response body isn't JSON" do
      stub_request(:put, "#{endpoint}/pots/pot_123/deposit").to_return(status: 500, body: "oops")

      expect { api_client.send(:put_form, "#{endpoint}/pots/pot_123/deposit", amount: 100) }
        .to raise_error(ApiAdaptor::HTTPInternalServerError) do |error|
          expect(error.error_details).to be_nil
        end
    end
  end
end
