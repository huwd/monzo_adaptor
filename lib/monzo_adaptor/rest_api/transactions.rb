# frozen_string_literal: true

require "cgi"

module MonzoAdaptor
  class RestApi
    # https://docs.monzo.com/#transactions
    module Transactions
      # Retrieve a single transaction by its id
      #
      # @param [String] transaction_id The id of the transaction
      # @param [Array<String>, nil] expand Fields to expand, e.g. ["merchant"]
      #
      # @return [Hash] the transaction
      def get_transaction(transaction_id, expand: nil)
        get_json(api_url("/transactions/%s", transaction_id, query: { "expand[]" => expand }))
      end

      # Retrieve the transactions on an account
      #
      # Note (per the docs): after 5 minutes from authentication, only the
      # last 90 days of transactions can be synced — fetch and store the
      # full history immediately after authenticating if you need it all.
      #
      # @param [String] account_id The account to retrieve transactions from
      # @param [String, nil] since RFC3339 timestamp or object id
      # @param [String, nil] before RFC3339 timestamp
      # @param [Integer, nil] limit Results per page (default 30, max 100)
      # @param [Array<String>, nil] expand Fields to expand on every
      #   transaction, e.g. ["merchant"]
      #
      # @return [Hash] the list of transactions
      def get_transactions(account_id, since: nil, before: nil, limit: nil, expand: nil)
        get_json(api_url("/transactions",
                         query: { account_id: account_id, since: since, before: before, limit: limit,
                                  "expand[]" => expand }))
      end

      # Monzo's largest page of transactions
      MAX_PAGE_SIZE = 100

      # Yield every transaction on an account, fetching page after page
      #
      # Each page after the first starts after the last transaction of the
      # one before, using Monzo's cursor pagination (since=<transaction id>),
      # until a page comes back shorter than page_size.
      #
      # Five minutes after a user authenticates, Monzo only returns the last
      # 90 days of transactions. Fetch the full history straight after
      # authenticating if you need it.
      #
      # @param [String] account_id The account to retrieve transactions from
      # @param [String, nil] since RFC3339 timestamp or transaction id to start after
      # @param [String, nil] before RFC3339 timestamp to stop before
      # @param [Integer] page_size Transactions to fetch per request, at most 100
      # @param [Array<String>, nil] expand Fields to expand on every
      #   transaction, e.g. ["merchant"]
      #
      # @yieldparam [Hash] transaction each transaction, oldest first
      #
      # @return [Enumerator<Hash>, nil] an Enumerator when no block is given;
      #   it fetches each page only when it is needed
      def each_transaction(account_id, since: nil, before: nil, page_size: MAX_PAGE_SIZE, expand: nil, &block)
        return enum_for(__method__, account_id, since:, before:, page_size:, expand:) unless block

        cursor = since
        loop do
          page = get_transactions(account_id, since: cursor, before: before, limit: page_size, expand: expand)
                 .to_hash.fetch("transactions")
          page.each(&block)
          break if page.size < page_size

          cursor = page.last.fetch("id")
        end
      end

      # Store key-value annotations against a transaction's metadata
      #
      # Metadata is private to your application. Setting a key's value to
      # an empty string deletes it. Setting the "notes" key updates the
      # transaction's top-level notes property.
      #
      # @param [String] transaction_id The id of the transaction to annotate
      # @param [Hash] metadata Metadata keys to set (or delete, with "")
      #
      # @return [ApiAdaptor::Response] the updated transaction
      def annotate_transaction(transaction_id, metadata:)
        patch_form(api_url("/transactions/%s", transaction_id), metadata: metadata)
      end
    end
  end
end
