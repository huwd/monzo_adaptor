# frozen_string_literal: true

require "json"

module MonzoAdaptor
  # Reads the events Monzo POSTs to a registered webhook URL.
  #
  # It takes the request body as a String and returns plain data, so it
  # works with any web framework.
  #
  # Monzo does not sign webhook requests, so anyone who knows the URL can
  # send one. Treat an event as a hint: fetch the transaction by its id with
  # RestApi#get_transaction before acting on it. Monzo also retries a
  # failed delivery up to 5 times, so the same event can arrive more than
  # once; use the transaction id to ignore repeats.
  #
  # @see https://docs.monzo.com/#webhooks
  module Webhook
    # Raised when a webhook body is not a Monzo event
    class InvalidPayload < MonzoAdaptor::Error; end

    # Parses a webhook request body
    #
    # @example
    #   event = MonzoAdaptor::Webhook.parse(request.body.read)
    #   if event["type"] == "transaction.created"
    #     transaction = api.get_transaction(event["data"]["id"]).parsed_content["transaction"]
    #   end
    #
    # @param [String] body the request body Monzo sent
    #
    # @return [Hash] the event, with its "type" (e.g. "transaction.created")
    #   and its "data"
    #
    # @raise [InvalidPayload] if the body is not JSON, or has no string type
    #   and object data
    def self.parse(body)
      event = JSON.parse(body)
      case event
      in Hash if [event["type"], event["data"]] in [String, Hash]
        event
      else
        raise InvalidPayload, "Monzo webhook body has no string type and object data"
      end
    rescue JSON::ParserError
      raise InvalidPayload, "Monzo webhook body is not JSON"
    end
  end
end
