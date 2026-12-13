# frozen_string_literal: true

require_relative "support/support"

module MonzoAdaptor
  module TestHelpers
    module RestApi
      # WebMock stubs for the Monzo /webhooks endpoints
      module Webhooks
        include MonzoAdaptor::TestHelpers::RestApi::Support

        # A transaction.created webhook body, as Monzo would POST it
        #
        # Use it to test the endpoint your application registers with
        # Monzo. It is a String, like the request body your endpoint reads.
        #
        # @param data [Hash, nil] the transaction; defaults to the example in
        #   Monzo's docs
        #
        # @return [String] the JSON body
        def transaction_created_webhook_body(data: nil)
          example = load_doc_example("_webhooks.md", "Transaction created")
          (data ? example.merge("data" => data) : example).to_json
        end

        ###############
        # POST /webhooks
        ###############

        # Stub a successful webhook registration
        #
        # @param response_body [Hash, nil] Optional response body
        #
        # @return [WebMock::RequestStub]
        def stub_register_webhook(response_body: nil)
          stub_rest_api_request(
            :post,
            "/webhooks",
            response_body: response_body || load_doc_example("_webhooks.md", "Registering a webhook")
          )
        end

        ###############
        # GET /webhooks
        ###############

        # Stub a successful webhooks list
        #
        # @param account_id [String] the account ID
        # @param response_body [Hash, nil] Optional response body
        #
        # @return [WebMock::RequestStub]
        def stub_get_webhooks(account_id, response_body: nil)
          stub_rest_api_request(
            :get,
            "/webhooks?account_id=#{account_id}",
            response_body: response_body || load_doc_example("_webhooks.md", "List webhooks")
          )
        end

        ###############################
        # DELETE /webhooks/:webhook_id
        ###############################

        # Stub a successful webhook deletion
        #
        # @param webhook_id [String] the webhook ID
        # @param response_body [Hash, nil] Optional response body
        #
        # @return [WebMock::RequestStub]
        def stub_delete_webhook(webhook_id, response_body: nil)
          stub_rest_api_request(
            :delete,
            "/webhooks/#{webhook_id}",
            response_body: response_body || load_doc_example("_webhooks.md", "Deleting a webhook")
          )
        end
      end
    end
  end
end
