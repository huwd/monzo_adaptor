# MonzoAdaptor

A Ruby wrapper around the [Monzo API](https://docs.monzo.com/), following the
same pattern as [`wikidata_adaptor`](https://github.com/huwd/wikidata_adaptor):
an [`api_adaptor`](https://github.com/huwd/api_adaptor)-based REST client with
one module per resource, plus mirrored WebMock test helpers for consumers.

It covers all nine of Monzo's documented resources (accounts, balance, pots,
transactions, feed items, attachments, receipts, webhooks, and the
`ping/whoami` auth check), OAuth2, and an optional typed value-object layer —
see below. It does not cover Monzo's Open Banking APIs (account information,
payment initiation, variable recurring payments and confirmation of funds),
which are only open to regulated third-party providers.

API documentation is published at
[huwd.github.io/monzo_adaptor](https://huwd.github.io/monzo_adaptor/).

## Installation

Add this line to your application's Gemfile:

```ruby
gem "monzo_adaptor"
```

## Usage

`MonzoAdaptor::RestApi` needs an access token — getting one is covered under
[OAuth](#oauth) below.

```ruby
api = MonzoAdaptor::RestApi.new("https://api.monzo.com", bearer_token: access_token)

accounts = api.get_accounts.parsed_content["accounts"]
account_id = accounts.first["id"]

balance = api.get_balance(account_id).parsed_content
balance["balance"] # => 5000 (minor units, e.g. pennies for GBP)
```

Every resource method returns a plain `Hash`/`Array` (via `ApiAdaptor::Response#parsed_content`) — not
a typed object. The [API documentation](https://huwd.github.io/monzo_adaptor/)
lists every method and its arguments.

### Identifying your application

Every request, OAuth included, sends a `User-Agent` that names your
application, then `monzo_adaptor` and `api_adaptor`:

```text
BookKeeper/3.1.0 (me@example.org) monzo_adaptor/1.1.0 api_adaptor/2.2.0
```

Set your application's details once, at startup:

```ruby
ApiAdaptor.configure do |config|
  config.app_name = "BookKeeper"
  config.app_version = "3.1.0"
  config.app_contact = "me@example.org" # an email address or URL
end
```

or in the environment, as `APP_NAME`, `APP_VERSION` and `APP_CONTACT`. Any
detail left unset is left out of the header, and api_adaptor warns once on
stderr; see [api_adaptor's User-Agent
documentation](https://github.com/huwd/api_adaptor#user-agent).

### Transaction history

Monzo limits how far back you can read. For five minutes after a user
authenticates, your client can fetch all of their transactions; after that,
only the last 90 days. If you need a user's full history, fetch and store it
straight after they authenticate.

`get_transactions` returns one page of at most 100. `each_transaction` follows
Monzo's pagination for you:

```ruby
api.each_transaction(account_id) do |transaction|
  store(transaction)
end

# Or, without a block, an Enumerator that fetches pages as it needs them:
api.each_transaction(account_id, since: "2026-01-01T00:00:00Z").first(10)
```

### Errors

`api_adaptor` maps HTTP status codes to exception classes
(`ApiAdaptor::HTTPNotFound`, `ApiAdaptor::HTTPUnauthorized`, ...).
`MonzoAdaptor::RestApi` additionally translates two Monzo-specific cases:

- `MonzoAdaptor::InsufficientPermissionsError` (HTTP 403) — most often means
  the user hasn't yet approved access to their data via Strong Customer
  Authentication in the Monzo app
- `MonzoAdaptor::RateLimitError` (HTTP 429) — the application is being rate
  limited

Both expose `#monzo_code` and `#monzo_message`, read from the response body,
for whatever Monzo actually sent (there's no documented enum of values to
match against).

## OAuth

`MonzoAdaptor::OAuth` implements the mechanics of Monzo's OAuth2 flow —
building the authorize URL, exchanging a code, refreshing, and logging out.
It deliberately does **not** handle the interactive part: launching a
browser, capturing the redirect, or waiting for the user to approve access
via Strong Customer Authentication in the Monzo app. That orchestration is
your application's job.

```ruby
oauth = MonzoAdaptor::OAuth.new(
  client_id: ENV.fetch("MONZO_CLIENT_ID"),
  client_secret: ENV.fetch("MONZO_CLIENT_SECRET"),
  redirect_uri: ENV.fetch("MONZO_REDIRECT_URI")
)

# 1. Send the user here to authorise your app
MonzoAdaptor::OAuth.authorize_url(
  client_id: ENV.fetch("MONZO_CLIENT_ID"),
  redirect_uri: ENV.fetch("MONZO_REDIRECT_URI"),
  state: SecureRandom.hex
)

# 2. Monzo redirects back to your redirect_uri with a `code` param —
#    exchange it for an access token. It won't have any permissions
#    until the user approves access in the Monzo app.
token = oauth.exchange_code(code)
token["access_token"]
token["refresh_token"] # only issued to confidential clients

# 3. Access tokens expire after a few hours (expires_in, in seconds).
#    Refresh when needed:
token = oauth.refresh(refresh_token)

# 4. Invalidate a token immediately (e.g. on user logout):
oauth.logout(access_token)
```

A failed request raises `MonzoAdaptor::OAuth::AuthenticationError`, exposing
`#http_code` and `#http_body`.

## Webhooks

Once you have registered a webhook with `register_webhook`, Monzo POSTs an
event to your URL each time a transaction is created.
`MonzoAdaptor::Webhook.parse` reads the request body:

```ruby
event = MonzoAdaptor::Webhook.parse(request.body.read)

if event["type"] == "transaction.created"
  transaction_id = event["data"]["id"]
end
```

It raises `MonzoAdaptor::Webhook::InvalidPayload` if the body is not a Monzo
event. Two things to handle yourself:

- **Monzo does not sign webhook requests**, so anyone who knows your URL can
  send one. Before acting on an event, fetch the transaction with
  `get_transaction(transaction_id)`.
- **Monzo retries a failed delivery up to 5 times**, so the same event can
  arrive more than once. Use the transaction id to ignore repeats.

In tests, `transaction_created_webhook_body` returns Monzo's documented
example as a JSON string. Pass `data:` to use your own transaction.

## Optional typed resources

`MonzoAdaptor::RestApi` always returns plain Hashes. If you'd rather work
with typed objects, `MonzoAdaptor::Resources` provides opt-in
[`Data.define`](https://docs.ruby-lang.org/en/3.2/Data.html)-based value
objects that you construct explicitly from a Hash you already have —
`RestApi` never returns them itself:

```ruby
accounts = api.get_accounts.parsed_content["accounts"]
account = MonzoAdaptor::Resources::Account.from_hash(accounts.first)
account.id
account.description
```

`.from_hash` accepts String or Symbol keys, defaults any field missing from
the hash to `nil`, and silently ignores keys it doesn't model — so it's safe
to point at a real, fuller API response rather than a purpose-built one.
`Metadatum` is the exception: metadata is a free-form store, so it keeps
unmodelled keys, such as your own `annotate_transaction` keys, in `#extra`.

Available: `Account`, `Balance`, `Pot`, `Transaction`, `Merchant`,
`ReceiptMerchant`, `Metadatum`. Note `Merchant` (the merchant on a
transaction) and `ReceiptMerchant` (the merchant info attached to a
receipt) are deliberately separate classes — Monzo's own docs call out
that they're different shapes, and the two barely overlap (`name` and
`online` are the only fields in common).

Field lists are ported from an earlier gem that
reverse-engineered Monzo's real JSON shapes (particularly `Metadatum`'s ~80
fields) over years of use, rather than re-derived from Monzo's public docs,
which don't cover most of them.

## Testing your application

`MonzoAdaptor::TestHelpers` provides [WebMock](https://github.com/bblimke/webmock)
stubs for every endpoint, so your tests never call Monzo. Each stub returns
the example response from Monzo's own API documentation unless you pass a
`response_body:`.

Add `webmock` to your Gemfile's test group, since this gem does not depend on
it, then include the helpers:

```ruby
require "webmock/rspec"
require "monzo_adaptor/test_helpers/rest_api"
require "monzo_adaptor/test_helpers/oauth"

RSpec.describe "my app" do
  include MonzoAdaptor::TestHelpers::RestApi
  include MonzoAdaptor::TestHelpers::OAuth

  it "reads a balance" do
    stub_get_balance("acc_123")

    api = MonzoAdaptor::RestApi.new(
      MonzoAdaptor::TestHelpers::RestApi::MONZO_REST_ENDPOINT,
      bearer_token: "token"
    )

    expect(api.get_balance("acc_123").parsed_content["balance"]).to eq(5000)
  end
end
```

The REST stubs answer requests to `https://api.test.monzo.com`, so point the
client under test at `MonzoAdaptor::TestHelpers::RestApi::MONZO_REST_ENDPOINT`,
or set the `MONZO_REST_ENDPOINT` environment variable to the endpoint your
application uses. The OAuth stubs answer requests to Monzo's real OAuth URLs,
which `MonzoAdaptor::OAuth` always uses.

## Testing philosophy

Monzo publishes no sandbox or test environment for its API — confirmed via
[community.monzo.com](https://community.monzo.com) threads, where the
feature has been requested but never built. So:

- Unit tests (`bundle exec rspec`) run entirely offline, against fixtures
  vendored from Monzo's own docs source
  ([`monzo/docs`](https://github.com/monzo/docs)), under
  `lib/monzo_adaptor/test_helpers/monzo_docs/`, which ships with the gem so
  the test helpers can use it.
- There are no tests that hit a real Monzo account.
- A separate check, tagged `contract: true` and excluded by default, fetches
  the live `monzo/docs` source and fails if it's drifted from the vendored
  copies:

  ```bash
  CONTRACT=1 bundle exec rspec spec/contract
  ```

  This is never run in CI (it needs network access to GitHub) — run it
  manually now and then, and after refreshing vendored docs:

  ```bash
  bin/refresh-monzo-docs
  ```

See `CLAUDE.md` for the full architecture and testing conventions.

## Development

```bash
bundle install
bundle exec rake   # runs rspec + rubocop
```

With [devenv](https://devenv.sh), `devenv shell` gives you Ruby 4.0, as CI
uses, and installs the bundle. With direnv, run `direnv allow` once to
enter it whenever you `cd` in. `devenv test` runs `bundle exec rake`.

## Releasing

A release is a pull request that changes `MonzoAdaptor::VERSION`, refreshes
`Gemfile.lock` and moves the `## [Unreleased]` entries in `CHANGELOG.md`
under a new `## [X.Y.Z] - YYYY-MM-DD` heading. Merging it starts the release:

1. CI runs every check on the merged commit on `main`. The release check
   then confirms the version changed, that `CHANGELOG.md` has its section,
   and that no `vX.Y.Z` tag exists on another commit.
2. The release job waits for a maintainer to approve it in the `release`
   environment.
3. It builds the gem and attaches it to a draft GitHub Release, with the
   version's changelog section as the notes.
4. It signs that gem with a [Sigstore](https://www.sigstore.dev/)
   attestation and pushes both to RubyGems with Trusted Publishing.
   RubyGems shows the attestation on the version's page, linking it to
   the workflow run that built it. If signing fails, nothing is pushed.
   To create a new gem, RubyGems also needs the owner's account ID, from
   the repository variable `RUBYGEMS_OWNER_ID`.
5. It publishes the GitHub Release, which creates the `vX.Y.Z` tag on the
   merged commit.

A merge that does not change the version publishes nothing, unless the
version's release failed before it was tagged. If the job fails, rerun it:
it reuses the draft's gem, skips a push RubyGems already has, and refuses to
continue if RubyGems has a different file for the version. A failure the job
cannot get past, such as a bug in the release script, is fixed in a pull
request as usual. Merging it resumes the release from the existing draft,
which keeps its original commit and gets its tag there. The [Release dry run](https://github.com/huwd/monzo_adaptor/actions/workflows/release.yml)
workflow builds and checks the gem from any branch without publishing.

## License

The gem is available as open source under the terms of the
[MIT License](LICENSE.txt).
