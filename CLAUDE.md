# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Project Overview

MonzoAdaptor is a Ruby gem that wraps the [Monzo API](https://docs.monzo.com/). It follows the same pattern as [`wikidata_adaptor`](https://github.com/huwd/wikidata_adaptor): `MonzoAdaptor::RestApi` extends `ApiAdaptor::Base`, and each API resource (Accounts, Balance, Pots, Transactions, etc.) is a separate module included into it. Corresponding test helper modules in `lib/monzo_adaptor/test_helpers/` provide WebMock stubs for consumers of the gem.

It is a from-scratch rebuild that deliberately ports proven logic — the OAuth/SCA flow, resource field knowledge — from an earlier, dormant private gem (2023) rather than re-deriving it, while adopting `api_adaptor`'s HTTP/error-handling layer and `wikidata_adaptor`'s test conventions.

## No Monzo sandbox

There is no official Monzo sandbox or test environment — confirmed via `community.monzo.com` threads: "API sandbox for testing purposes" is an unfulfilled feature request, and the "API Playground" on developers.monzo.com is just an authenticated console against your **real** account, not a test double. Do not build tooling that assumes a sandbox exists.

Consequences:

- No integration test suite runs against a live Monzo account, ever (unlike `wikidata_adaptor`'s docker-compose Wikibase integration tests).
- Instead, default unit tests run offline against fixtures vendored from Monzo's own public docs source, [`github.com/monzo/docs`](https://github.com/monzo/docs) (Slate-format Markdown, one file per resource under `source/includes/`, each with real request/response examples).
- A separate, non-CI "contract" check refreshes and diffs those vendored fixtures against the live docs source, to catch drift. It never touches a real Monzo account.

## Commands

```bash
# Optional: Ruby 4.0 and the bundle, via Nix (or direnv allow)
devenv shell
# bundle exec rake inside the devenv
devenv test

# Run all checks (specs + rubocop)
bundle exec rake

# Unit tests only
bundle exec rspec

# Single test file
bundle exec rspec spec/monzo_adaptor/rest_api/accounts_spec.rb

# Mutation testing: code changed on this branch, as CI runs it; or everything
bundle exec mutant run --since origin/main
bundle exec mutant run

# Check Gemfile.lock for gems with known advisories
bundle exec bundle-audit check --update

# Lint
# .rubocop_todo.yml lists files with existing offences, to shrink rather
# than grow
bundle exec rubocop

# Refresh vendored Monzo docs fixtures from github.com/monzo/docs (manual only)
bin/refresh-monzo-docs

# Contract check: diff vendored fixtures against the live docs source
# (network access, excluded from the default suite and from CI)
CONTRACT=1 bundle exec rspec spec/contract

# Generate YARD documentation to doc/, failing on warnings as CI does
bundle exec yard doc --fail-on-warning

# List undocumented objects; keep this at 100%
bundle exec yard stats --list-undoc
```

The `Docs` workflow builds the YARD documentation on every pull request and publishes it to GitHub Pages from `main`.

## Architecture

- **`lib/monzo_adaptor/rest_api.rb`** — Main client class, inherits `ApiAdaptor::Base`, includes all resource modules. Overrides `get_json`/`post_json`/etc. to translate Monzo's 403/429 responses into `MonzoAdaptor::InsufficientPermissionsError`/`MonzoAdaptor::RateLimitError`.
- **`lib/monzo_adaptor/rest_api/`** — One module per API resource (whoami, accounts, balance, pots, transactions, feed_items, attachments, receipts, webhooks). Methods return plain parsed Hashes/Arrays — not typed objects.
- **`lib/monzo_adaptor/oauth.rb`** — `MonzoAdaptor::OAuth`, a standalone client for the OAuth2 handshake (authorize URL, code exchange, refresh, logout). Deliberately **not** an `ApiAdaptor::Base` subclass: Monzo's token endpoint requires `application/x-www-form-urlencoded` bodies, and `api_adaptor`'s `JSONClient` only ever sends JSON. Exposes pure, non-interactive primitives only — no browser-launching or terminal prompts live in this gem; that orchestration belongs to a consumer.
- **`lib/monzo_adaptor/webhook.rb`** — `MonzoAdaptor::Webhook.parse`, which reads the body of a webhook Monzo sends. Monzo doesn't sign webhooks, so its docs tell users to confirm a transaction by fetching it.
- **`lib/monzo_adaptor/resources/`** — Optional, opt-in typed wrappers (`Data.define`-based value objects) around the Hashes `RestApi` returns, for consumers who want them. `RestApi` never returns these itself.
- **`lib/monzo_adaptor/test_helpers/`** — Mirrors `rest_api/` structure, providing `stub_*` methods for WebMock-based testing, defaulting to examples loaded from vendored docs fixtures.
- **`spec/monzo_adaptor/rest_api/`** — Unit tests using WebMock stubs.
- **`lib/monzo_adaptor/test_helpers/monzo_docs/`** — Vendored copies of the `monzo/docs` markdown files this gem depends on. They live under `lib/` because the test helpers load their default examples from them, so they must ship with the gem.
- **`spec/contract/`** — Tagged `contract: true`, excluded by default; fetches the live `monzo/docs` source and fails if it has drifted from the vendored copies.

## Testing Conventions

- Unit tests use `include MonzoAdaptor::TestHelpers::RestApi` for stubbing.
- Contract specs are tagged `contract: true` and excluded by default; enabled with `CONTRACT=1`. They hit `raw.githubusercontent.com` only — no other network access is permitted in specs.
- Coverage is enforced via SimpleCov when `CI` is set: at least 99% of lines and 95% of branches overall, and 95% and 80% in each file (see `spec/spec_helper.rb`). `CI=1 bundle exec rspec` applies the gates locally.

## Mutation testing

CI fails a pull request with any surviving mutation in the code it
changes. Kill a survivor with a spec, or rewrite code whose mutation
makes no difference. mutant runs only the specs of the most specific
matching `describe`: specs under `describe "#get_pots"` in `Pots`'
spec file are the only ones it runs against `Pots#get_pots`, so they
must cover it fully. Specs for shared private code, such as form
requests and URL building, sit in groups described by a plain string
(`describe "form requests"`), which mutant runs against every method.
Use `# mutant:disable - <reason>` above a method only for a truly
equivalent mutation. The test helpers are not mutated.

Build every request URL with `api_url("/pots/%s/deposit", pot_id,
query: { ... })`, which escapes each path segment and form-encodes the
query; never interpolate a caller's value into a URL.

## Property-based tests

```bash
bundle exec rspec spec/properties                                           # Fixed seed, as CI runs them
RANTLY_COUNT=1000 PROPERTY_SEED=$RANDOM bundle exec rspec spec/properties   # More, new cases
```

`spec/properties` generates inputs with Rantly for request URLs (IDs in
path segments, query values), form bodies and `Metadatum.from_hash`.
Each example seeds Ruby's random number generator from `PROPERTY_SEED`
and its own description, so a failure is repeatable: rerun with the
seed it prints. Give any bug a property finds its own example-based
regression spec as well.

## Code quality reports

```bash
gem install debride -v 1.15.2   # Once; it runs outside the bundle
bundle exec rake quality         # RubyCritic smells and score, then debride
```

RubyCritic writes an HTML report to `tmp/rubycritic`. The advisory
`quality` CI job compares a pull request's score with the base branch,
failing when it drops by more than a point, and lists debride's
findings in the job summary; it never blocks a merge. Add public API that only the gem's users call to
`.debride-allowlist`, and delete anything else debride finds.

## Releases

Merging a version bump to `main` releases it. A release pull request only changes `MonzoAdaptor::VERSION` (and the gem's own entry in `Gemfile.lock`) and moves the `## [Unreleased]` changelog entries under a new `## [X.Y.Z] - YYYY-MM-DD` heading. The gem stays at `0.0.0` until its first release.

The `release-check` and `release` jobs at the end of `.github/workflows/ci.yml` run `.github/scripts/release.rb`, after every blocking job passes on a push to `main` that changes the version:

- Check that `CHANGELOG.md` has the version's section and that its tag is free
- Wait for a maintainer to approve the `release` environment
- Draft a GitHub Release with the built gem and the changelog notes
- Sign that gem with Sigstore and publish it, with the attestation, to RubyGems using Trusted Publishing (OIDC). sigstore-cli is pinned in `.github/release/Gemfile.lock`
- Publish the GitHub Release, which tags the commit

Every step can be rerun after a failure. When a rerun cannot succeed, merge a fix: a push to `main` that leaves the version unchanged resumes its release while the version has a changelog section but no tag, reusing the draft and tagging the draft's commit. RubyGems' trusted publisher names `ci.yml` and the `release` environment, so the release jobs must stay in `ci.yml`. `release.rb` is shared with `api_adaptor`; keep the two in step. To check a build without publishing, run the "Release dry run" workflow (`release.yml`) by hand.

## Environment Variables

- `CONTRACT` — Set to `1` to run the docs-drift contract check (network access, not run in CI).

## Git Standards

Never commit to the main branch. Always create a new branch with a sensible, conventional-commit-prefixed name (`feat/`, `fix/`, `chore/`, etc.) and open a Pull Request.

## Commit Standards

Follows [Conventional Commits](https://www.conventionalcommits.org/en/v1.0.0/): `<type>[optional scope]: <description>`.

- **Types**: `feat`, `fix`, `docs`, `style`, `refactor`, `perf`, `test`, `build`, `ci`, `chore`
- **Subject line** — max 50 characters, no trailing period, imperative mood
- **Body** — separated from subject by a blank line, wrapped at 72 characters, explains *why* not just *what*
- **Atomic commits** — each commit is a self-contained logical unit; avoid needing "and" in the subject line

## Changelog

Record each change a user of the gem would notice under `## [Unreleased]` in `CHANGELOG.md`, in the same pull request as the change. Use the Keep a Changelog categories (`Added`, `Changed`, `Fixed`, `Removed`, `Security`), and describe the effect for someone upgrading rather than the implementation. Leave out internal changes such as tests and CI.

## Development Workflow (TDD)

When adding a new resource or method, follow red-green-refactor, committing between each step:

1. **Red** — add `describe` blocks calling `stub_*` and API methods that don't exist yet. Verify `bundle exec rubocop` passes and `bundle exec rspec` fails on the new cases. Commit.
2. **Green** — add `stub_*` helpers and implement the API method(s), backed by a vendored `monzo/docs` fixture. Verify `bundle exec rake` passes. Commit.
3. **Refactor** — clean up while keeping tests green. Commit.

## Style

- Double quotes for strings
- Ruby >= 3.3
