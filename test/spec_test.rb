# frozen_string_literal: true

require "test_helper"

# Fails when the vendored openapi.json and the client drift apart.
class SpecTest < Minitest::Test
  include ClientHelpers

  VENDORED = File.expand_path("../openapi.json", __dir__)
  SHARED = File.expand_path("../../openapi.json", __dir__)
  SPEC = JSON.parse(File.read(VENDORED, encoding: "UTF-8"))

  TEXT = { body: "# x", headers: { "content-type" => "text/markdown; charset=utf-8" } }.freeze

  CALLS = {
    "convert" => [:convert_result, ->(c) { c.convert("@NASA") }],
    "convertByQuery" => [:convert_result, ->(c) { c.convert_by_query("@NASA") }],
    "listReplies" => [:replies_result, ->(c) { c.replies("https://x.com/a/status/1") }],
    "getCredits" => [:credit_balance, lambda(&:credits)],
    "swapProfile" => [nil, ->(c) { c.swap_profile("NASA") }],
    "swapPost" => [nil, ->(c) { c.swap_post("NASA", "20") }]
  }.freeze

  MODELS = %w[UserLite User VideoVariant Media Article Poll Card Tweet Billing ConvertResult
              RepliesResult CreditBalance].freeze

  def test_vendored_spec_matches_the_shared_one
    skip "No shared openapi.json next to the repository" unless File.file?(SHARED)

    assert_equal JSON.parse(File.read(SHARED, encoding: "UTF-8")), SPEC
  end

  def test_every_operation_has_a_method_that_calls_it
    seen = []
    SPEC["paths"].each do |path, operations|
      operations.each do |verb, operation|
        next if operation["tags"].include?("CLI login")

        id = operation["operationId"]
        fixture, call = CALLS.fetch(id) { flunk "No client method for operation #{id}" }
        WebMock.reset!
        pattern = /\A#{Regexp.escape(BASE)}#{path.split(/\{[^}]+\}/, -1).map { |p| Regexp.escape(p) }.join('[^/?]+')}
                  (\?.*)?\z/x
        stub = stub_request(verb.to_sym, pattern).to_return(fixture ? json(Fixtures.public_send(fixture)) : TEXT)

        call.call(client)

        assert_requested stub
        seen << id
      end
    end
    assert_equal CALLS.keys.sort, seen.sort
  end

  def test_error_codes_match
    assert_equal SPEC.dig("components", "schemas", "ErrorCode", "enum").sort, TwitterViewer::ErrorCode::ALL.sort
  end

  def test_models_cover_every_schema_property
    MODELS.each do |name|
      model = TwitterViewer.const_get(name)
      assert_equal SPEC.dig("components", "schemas", name, "properties").keys.sort,
                   model.attributes.values.map { |a| a[:key] }.sort, name
    end
  end

  def test_options_cover_the_convert_request
    options = %w[url format scope stats max replies reposts paper]

    assert_equal SPEC.dig("components", "schemas", "ConvertRequest", "properties").keys.sort, options.sort
  end
end
