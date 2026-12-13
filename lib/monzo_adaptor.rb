# frozen_string_literal: true

require "api_adaptor"

require_relative "monzo_adaptor/version"

# A Ruby client for the Monzo API.
#
# @see MonzoAdaptor::RestApi for the REST API
# @see MonzoAdaptor::OAuth for the OAuth2 handshake
# @see MonzoAdaptor::Resources for optional typed wrappers
module MonzoAdaptor
  # Base error class for MonzoAdaptor exceptions
  class Error < StandardError; end
end

require_relative "monzo_adaptor/errors"
require_relative "monzo_adaptor/rest_api"
require_relative "monzo_adaptor/oauth"
require_relative "monzo_adaptor/resources"
require_relative "monzo_adaptor/webhook"
