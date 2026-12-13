# frozen_string_literal: true

require_relative "lib/monzo_adaptor/version"

Gem::Specification.new do |spec|
  spec.name = "monzo_adaptor"
  spec.version = MonzoAdaptor::VERSION
  spec.authors = ["Huw Diprose"]
  spec.email = ["mail@huwdiprose.co.uk"]

  spec.summary = "An API wrapper to interact with the Monzo API"
  spec.description = "Use the Monzo REST and OAuth2 APIs from Ruby"
  spec.homepage = "https://github.com/huwd/monzo_adaptor"
  spec.license = "MIT"
  spec.required_ruby_version = ">= 3.3.0"

  spec.metadata["homepage_uri"] = spec.homepage
  spec.metadata["source_code_uri"] = "https://github.com/huwd/monzo_adaptor"
  spec.metadata["documentation_uri"] = "https://huwd.github.io/monzo_adaptor/"
  spec.metadata["changelog_uri"] = "https://github.com/huwd/monzo_adaptor/blob/main/CHANGELOG.md"

  # Ship the library, including the vendored Monzo docs the test helpers
  # load, plus the README, changelog and licence. Listing what to include,
  # rather than what to leave out, keeps new development files out of the
  # gem. spec/packaging_spec.rb checks the result.
  spec.files = Dir.chdir(__dir__) do
    `git ls-files -z -- lib README.md CHANGELOG.md LICENSE.txt`.split("\x0")
  end
  spec.bindir = "exe"
  spec.executables = spec.files.grep(%r{\Aexe/}) { |f| File.basename(f) }
  spec.require_paths = ["lib"]

  spec.add_dependency "api_adaptor", "~> 2.0"
  spec.add_dependency "rest-client", "~> 2.1"

  spec.metadata["rubygems_mfa_required"] = "true"
end
