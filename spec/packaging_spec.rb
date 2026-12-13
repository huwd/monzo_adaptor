# frozen_string_literal: true

# This checks the gemspec, not a class.
RSpec.describe "monzo_adaptor.gemspec" do # rubocop:disable RSpec/DescribeClass
  let(:root) { File.expand_path("..", __dir__) }
  let(:files) { Gem::Specification.load(File.join(root, "monzo_adaptor.gemspec")).files }

  it "packages only the library, its docs and the licence" do
    expect(files).to all(match(%r{\A(lib/.+|README\.md|CHANGELOG\.md|LICENSE\.txt)\z}))
  end

  it "packages every file under lib" do
    expected = Dir.chdir(root) { Dir.glob("lib/**/*").select { |path| File.file?(path) } }

    expect(files).to include(*expected)
  end

  it "packages the vendored Monzo docs the test helpers load" do
    expect(files).to include("lib/monzo_adaptor/test_helpers/monzo_docs/_accounts.md")
  end

  it "packages the README, changelog and licence" do
    expect(files).to include("README.md", "CHANGELOG.md", "LICENSE.txt")
  end
end
