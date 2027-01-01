# frozen_string_literal: true

require_relative "support/support"

module MonzoAdaptor
  module TestHelpers
    module RestApi
      # WebMock stubs for the Monzo /transactions endpoints
      module Transactions
        include MonzoAdaptor::TestHelpers::RestApi::Support

        ###############################
        # GET /transactions/:transaction_id
        ###############################

        # Stub a successful single transaction retrieval
        #
        # @param transaction_id [String] the transaction ID
        # @param response_body [Hash, nil] Optional response body
        #
        # @return [WebMock::RequestStub]
        def stub_get_transaction(transaction_id, expand: [], response_body: nil)
          query = expand.map { |field| "expand[]=#{field}" }.join("&")
          path = "/transactions/#{transaction_id}#{"?#{query}" unless query.empty?}"
          stub_rest_api_request(
            :get,
            path,
            response_body: response_body || load_doc_example("_transactions.md", "Retrieve transaction")
          )
        end

        ###############################
        # GET /transactions
        ###############################

        # Stub the pages that RestApi#each_transaction requests
        #
        # Each page is stubbed for the request each_transaction makes for it:
        # the first from since, and each later one from the last transaction
        # of the page before. If the last page is full, an empty page follows
        # it, as each_transaction asks for one more.
        #
        # @param account_id [String] the account ID
        # @param pages [Array<Array<Hash>>] the transactions on each page
        # @param page_size [Integer] the page_size passed to each_transaction
        # @param filters [Hash] the since, before and expand passed to
        #   each_transaction, if any
        # @option filters [String, nil] :since where each_transaction starts
        # @option filters [String, nil] :before where each_transaction stops
        # @option filters [Array<String>] :expand the fields it expands
        #
        # @raise [ArgumentError] for a filter each_transaction does not take
        #
        # @return [Array<WebMock::RequestStub>] one stub per page
        def stub_each_transaction(account_id, pages:, page_size: 100, **filters)
          unknown = filters.keys - EACH_TRANSACTION_FILTERS
          raise ArgumentError, "unknown keywords: #{unknown.join(", ")}" unless unknown.empty?

          pages += [[]] if pages.empty? || pages.last.size == page_size
          cursor = filters[:since]
          pages.map do |page|
            query = each_transaction_query(account_id, cursor, filters, page_size)
            stub = stub_rest_api_request(:get, "/transactions", with: { query: query },
                                                                response_body: { "transactions" => page })
            cursor = page.last&.fetch("id")
            stub
          end
        end

        # The keywords stub_each_transaction takes besides pages and page_size
        EACH_TRANSACTION_FILTERS = %i[since before expand].freeze

        # The query each_transaction sends for the page after cursor
        #
        # @return [Hash{String => String, Array<String>}]
        def each_transaction_query(account_id, cursor, filters, page_size)
          query = { account_id: account_id, since: cursor, before: filters[:before], limit: page_size }
          query = query.compact.transform_values(&:to_s)
          expand = Array(filters[:expand]).map(&:to_s)
          query["expand"] = expand unless expand.empty?
          query
        end

        # Stub a successful transactions list
        #
        # @param account_id [String] the account ID
        # @param response_body [Hash, nil] Optional response body
        #
        # @return [WebMock::RequestStub]
        def stub_get_transactions(account_id, response_body: nil)
          stub_rest_api_request(
            :get,
            "/transactions",
            with: { query: hash_including("account_id" => account_id) },
            response_body: response_body || list_transactions_response_fixture
          )
        end

        # monzo/docs' "List transactions" JSON example has a trailing comma
        # after the last array element, which isn't valid JSON (verified
        # against the live source, not just our vendored copy — see
        # spec/contract/docs_sync_spec.rb). Hand-corrected here rather than
        # in the vendored file, so the contract check keeps comparing byte
        # for byte against what Monzo actually publishes.
        #
        # @return [Hash]
        def list_transactions_response_fixture
          {
            transactions: [
              {
                amount: -510,
                created: "2015-08-22T12:20:18Z",
                currency: "GBP",
                description: "THE DE BEAUVOIR DELI C LONDON        GBR",
                id: "tx_00008zIcpb1TB4yeIFXMzx",
                merchant: "merch_00008zIcpbAKe8shBxXUtl",
                metadata: {},
                notes: "Salmon sandwich 🍞",
                is_load: false,
                settled: "2015-08-23T12:20:18Z",
                category: "eating_out"
              },
              {
                amount: -679,
                created: "2015-08-23T16:15:03Z",
                currency: "GBP",
                description: "VUE BSL LTD            ISLINGTON     GBR",
                id: "tx_00008zL2INM3xZ41THuRF3",
                merchant: "merch_00008z6uFVhVBcaZzSQwCX",
                metadata: {},
                notes: "",
                is_load: false,
                settled: "2015-08-24T16:15:03Z",
                category: "eating_out"
              }
            ]
          }
        end

        ###############################
        # PATCH /transactions/:transaction_id
        ###############################

        # Stub a successful transaction annotation
        #
        # @param transaction_id [String] the transaction ID
        # @param response_body [Hash, nil] Optional response body
        #
        # @return [WebMock::RequestStub]
        def stub_annotate_transaction(transaction_id, response_body: nil)
          stub_rest_api_request(
            :patch,
            "/transactions/#{transaction_id}",
            response_body: response_body || load_doc_example("_transactions.md", "Annotate transaction")
          )
        end
      end
    end
  end
end
