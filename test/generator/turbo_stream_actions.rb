require "cybertrain/test"
require "prism"
require "cybertrain/cli/port/scan/views"
require "cybertrain/check/types/framework"
require "cybertrain/preview"
require "cybertrain"
require "cybertrain/streams"

# CyberTrain's CLI holds, as data, the actions `turbo_stream` answers in a
# template: `cybertrain port` and `cybertrain check` cannot read this
# package's sources. This holds both lists to TurboStreamBuilder#build.
# From CyberTrain's test/cruby/port_views.rb and check_types.rb.
# CRuby only: run it with this package, a checkout of CyberTrain and the
# packages that needs (spinel-http, spinel-telemetry) on the load path, as
# script/test --cruby builds it.

BUILDER = File.read(File.expand_path("../../cybertrain/template/turbo_stream_builder.rb", __dir__))
ACTIONS = BUILDER[/^      def build\(.*?^      end/m].scan(/when :(\w+)/).flatten.sort.freeze

test "the actions of turbo_stream are those it answers" do
  assert_equal ACTIONS, Cybertrain::CLI::Port::TemplateHelpers::STREAM_ACTIONS.sort
end

test "the check knows the same actions" do
  assert_equal ACTIONS, Cybertrain::Check::Types::Framework::TURBO_STREAM.sort
end

# Every name some table of the check has, and those Ruby's own classes have.
KINDS = %i[string safe integer float time array hash errors params page keyset_page form turbo_stream].freeze
NAMES = (KINDS.flat_map { |kind| Cybertrain::Check::Types::Framework.template_methods(kind).to_a } +
         [String, Integer, Float, Symbol, Time, Array, Hash, NilClass].flat_map { |one| one.instance_methods(false).map(&:to_s) })
        .uniq.grep(/\A[a-z]\w*[?]?\z/).sort.freeze

def answers?(name, text)
  template = Cybertrain::Template::Template.parse(text, "truth")
  Cybertrain::Template::Interpreter.new(Cybertrain::Views.detached_helpers).render(template, {})
  true
rescue StandardError => e
  !e.message.match?(/undefined method '#{Regexp.escape(name)}'|(?:takes no|without a) block/)
end

test "the check's table of turbo_stream, by calling every name on it, with a block and without" do
  answered = NAMES.select do |name|
    ["<%= turbo_stream.#{name} %>", "<%= turbo_stream.#{name} { |one| one } %>"].any? { |text| answers?(name, text) }
  end
  known = Cybertrain::Check::Types::Framework.template_methods(:turbo_stream).to_a
  assert_equal [[], []], [answered - known, (known & NAMES) - answered]
end

Cybertrain::Test.run!
