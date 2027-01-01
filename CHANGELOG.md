# Changelog

All notable changes to this project are documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

## [1.1.0] - 2027-01-01

### Added

- Support for Ruby 4.1. Every change is now tested on Ruby 3.3, 3.4,
  4.0 and 4.1.
- An `expand:` option for `RestApi#get_transactions` and `RestApi#each_transaction`, so a list of transactions can include each merchant's details with `expand: ["merchant"]`, as `get_transaction` already allowed. `stub_each_transaction` takes the same option.
- Each published gem carries a Sigstore attestation, so RubyGems.org
  shows the workflow run that built it. 1.0.0 was published without one.

### Changed

- Requests name `monzo_adaptor/<version>` in their `User-Agent`, after
  your application's name, version and contact, on OAuth and form
  requests as well as JSON ones. Set those details with
  `ApiAdaptor.configure` or `APP_NAME`, `APP_VERSION` and `APP_CONTACT`;
  see the README.
- Needs api_adaptor 2.2 or later, which builds that header.

## [1.0.0] - 2026-12-13

### Added

- `MonzoAdaptor::RestApi`, a client for all nine of Monzo's documented resources: `ping/whoami`, accounts, balance, pots, transactions, feed items, attachments, receipts and webhooks. Methods return the parsed JSON as plain hashes and arrays.
- `RestApi#each_transaction`, which yields every transaction on an account, fetching page after page with Monzo's cursor pagination. Without a block it returns an `Enumerator`, which fetches each page only when it is needed. `stub_each_transaction` stubs the pages it requests.
- `MonzoAdaptor::InsufficientPermissionsError` for HTTP 403 responses, which usually mean the user has not yet approved access in the Monzo app, and `MonzoAdaptor::RateLimitError` for HTTP 429. Both expose `#monzo_code` and `#monzo_message` from the response body.
- `MonzoAdaptor::OAuth`, for the OAuth2 flow: building the authorise URL, exchanging a code, refreshing a token and logging out. It uses the same timeout and `User-Agent` as the REST client, and accepts a `timeout:` option.
- Optional typed wrappers under `MonzoAdaptor::Resources`, built with `.from_hash` from the hashes the client returns: `Account`, `Balance`, `Pot`, `Transaction`, `Merchant`, `ReceiptMerchant` and `Metadatum`. `Metadatum#extra` keeps metadata keys the gem does not model.
- `MonzoAdaptor::Webhook.parse`, which reads the body of a webhook Monzo sends and returns its `type` and `data`, raising `MonzoAdaptor::Webhook::InvalidPayload` for anything else. `transaction_created_webhook_body` gives Monzo's documented example for tests.
- WebMock stubs for applications' own tests, in `MonzoAdaptor::TestHelpers::RestApi` and `MonzoAdaptor::TestHelpers::OAuth`, defaulting to the examples in Monzo's API documentation.
- API documentation at <https://huwd.github.io/monzo_adaptor/>.
- Requires Ruby 3.3 or later.
