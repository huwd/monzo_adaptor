# frozen_string_literal: true

require "spec_helper"
require "support/property_helper"

# Described with a string rather than a class, so that mutant, which picks
# specs by the class or method they describe, keeps using the example
# specs; these properties are slower, and draw new cases with each seed.
#
# Rantly runs each property_of block on its own generator object, where
# these helper methods cannot be seen. So each example takes the procs it
# needs into locals first, and the block runs them with call(...).
RSpec.describe "Property: requests and responses", :property do
  let(:endpoint) { "https://api.test.monzo.com" }
  let(:api) { MonzoAdaptor::RestApi.new(endpoint, bearer_token: "token") }

  # Characters that need escaping, or are easy to mishandle, in a URL or
  # form body, alongside plain ones.
  def tricky_text(min_length)
    tricky = ["t", "x", "0", "_", " ", "&", "=", "?", "#", "/", ".", "%", "+", ";", "[", "]", "é", "漢", "🙂"]
    proc { array(range(min_length, 8)) { choose(*tricky) }.join }
  end

  # The URL the given block asked get_json for.
  def requested_url
    url = nil
    allow(api).to receive(:get_json) { |requested| url = requested }
    yield
    url
  end

  describe "request URLs" do
    it "puts any ID in exactly one path segment, which decodes back to it" do
      text = tricky_text(1)

      property_of { call(text) }.check do |id|
        next if [".", ".."].include?(id)

        uri = URI.parse(requested_url { api.get_transaction(id) })

        expect(uri.path.split("/", -1)).to eq(["", "transactions", ERB::Util.url_encode(id)])
        expect(URI.decode_uri_component(uri.path.split("/").last)).to eq(id)
        expect([uri.query, uri.fragment]).to eq([nil, nil])
      end
    end

    it "sends each query value given, as given, and leaves out nil ones" do
      text = tricky_text(0)

      property = property_of do
        [call(text), boolean ? call(text) : nil, boolean ? call(text) : nil, boolean ? range(1, 100) : nil]
      end

      property.check do |account_id, since, before, limit|
        uri = URI.parse(requested_url { api.get_transactions(account_id, since:, before:, limit:) })
        expected = { "account_id" => account_id, "since" => since, "before" => before, "limit" => limit&.to_s }

        expect(URI.decode_www_form(uri.query)).to eq(expected.compact.to_a)
      end
    end
  end

  describe "form bodies" do
    before { stub_request(:patch, %r{\Ahttps://api\.test\.monzo\.com/transactions/}).to_return(body: "{}") }

    it "sends annotation metadata values as given, whatever they contain" do
      text = tricky_text(0)
      key = proc { sized(range(1, 6)) { string(:lower) } }

      property_of { dict(range(1, 4)) { [call(key), call(text)] } }.check do |metadata|
        WebMock::RequestRegistry.instance.reset!
        api.annotate_transaction("tx_1", metadata:)

        sent = metadata.map { |name, value| ["metadata[#{name}]", value] }
        request = a_request(:patch, "#{endpoint}/transactions/tx_1")
                  .with { |req| URI.decode_www_form(req.body) == sent }
        expect(request).to have_been_made
      end
    end
  end

  describe "Metadatum.from_hash" do
    it "keeps every field it does not model in extra, and only those" do
      modelled = MonzoAdaptor::Resources::Metadatum.members.map(&:to_s) - ["extra"]
      unmodelled = proc { "x_#{sized(range(1, 8)) { string(:lower) }}" }
      text = tricky_text(0)

      property = property_of do
        known = dict(range(0, 5)) { [choose(*modelled), call(text)] }
        unknown = dict(range(0, 5)) { [call(unmodelled), call(text)] }
        [known, unknown, boolean]
      end

      property.check do |known, unknown, symbol_keys|
        hash = known.merge(unknown)
        hash = hash.transform_keys(&:to_sym) if symbol_keys
        metadatum = MonzoAdaptor::Resources::Metadatum.from_hash(hash)

        expect(metadatum.extra).to eq(unknown)
        known.each { |name, value| expect(metadatum.public_send(name)).to eq(value) }
        (modelled - known.keys).each { |name| expect(metadatum.public_send(name)).to be_nil }
      end
    end
  end
end
