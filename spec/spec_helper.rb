# frozen_string_literal: true

# mutant loads this file to run each mutation's specs. Coverage of those
# partial runs means nothing, and with CI set the gates below would fail
# the mutant job, so SimpleCov stays off when mutant is running.
unless defined?(Mutant)
  require "simplecov"
  SimpleCov.start do
    enable_coverage :branch
    skip "/spec/"

    # CI providers set CI to "true"; any value turns the gates on, so a
    # focused local run, such as the contract specs alone, reports without
    # failing. Set from the measured 100% of 405 lines and 24 branches.
    if ENV["CI"]
      coverage(:line) do
        minimum 99
        minimum 95, per: :file
      end
      coverage(:branch) do
        minimum 95
        minimum 80, per: :file
      end
    end
  end
end

require "monzo_adaptor"
require "webmock/rspec"

if ENV["CONTRACT"] == "1"
  WebMock.disable_net_connect!(allow: "raw.githubusercontent.com")
else
  WebMock.disable_net_connect!
end

RSpec.configure do |config|
  # Enable flags like --only-failures and --next-failure
  config.example_status_persistence_file_path = ".rspec_status"

  # Disable RSpec exposing methods globally on `Module` and `main`
  config.disable_monkey_patching!

  config.expect_with :rspec do |c|
    c.syntax = :expect
  end

  # Fixed application details for api_adaptor's User-Agent, so headers
  # are the same whatever APP_* the environment has, and api_adaptor does
  # not warn that they are unset.
  config.before do
    ApiAdaptor.reset_configuration!
    ApiAdaptor.configure do |c|
      c.app_name = "MonzoSpecs"
      c.app_version = "1.0"
      c.app_contact = "specs@example.com"
    end
  end

  # Contract specs hit the real monzo/docs source on GitHub to check our
  # vendored fixtures haven't drifted. They're excluded by default, and
  # never run in CI — see spec/contract/README.md.
  config.filter_run_excluding contract: true unless ENV["CONTRACT"] == "1"
end
