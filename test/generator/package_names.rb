require "cybertrain/test"
require "cybertrain/cli"
require "cybertrain/cli/package_migration"
require "cybertrain/generator/helper_scan"
require "cybertrain/generator/fixture_scan"
require "cybertrain/generator/test_requires"
require "cybertrain/preview"
require "cybertrain"
require "cybertrain/streams"
require "cybertrain/test_help/streams"

# CyberTrain holds this package's names as data: gen refuses an application's
# method of the same name and says which line a helper needs, and `cybertrain
# update` finds the applications that use the streams. This holds those lists
# to what the package defines, both ways: a name added here has to be added
# there. CRuby only, as turbo_stream_actions.rb beside it.

ROOT = File.expand_path("../..", __dir__)
CLI = Cybertrain::CLI
Migration = CLI::PackageMigration
MOVE = Migration::MOVES.find { |one| one[0] == "streams" }

# The `HOTWIRE_...` list of CyberTrain's script/check-reserved-names, which
# runs its checks when it is loaded.
framework = File.expand_path("../..", $LOADED_FEATURES.find { |path| path.end_with?("/cybertrain/cli.rb") })
CHECK = File.read(File.join(framework, "script/check-reserved-names"))

def hotwire_list(name)
  CHECK[/^#{name} = %w\[([^\]]*)\]/, 1].to_s.split.sort
end

def ours?(location)
  !location.nil? && location[0].start_with?("#{ROOT}/cybertrain/")
end

# The instance methods this package gives to a class, private ones too.
def added_to(klass)
  names = klass.instance_methods(false) + klass.private_instance_methods(false)
  names.select { |name| ours?(klass.instance_method(name).source_location) }.map(&:to_s).sort
end

ACTIONS = added_to(Cybertrain::Controller)
ASSERTIONS = added_to(Object).freeze
# What a template can call: the names of the feature's `when`.
VIEW_HELPERS = File.read("#{ROOT}/cybertrain/streams.rb")[/^    def feature_helper\?.*?^    end/m].scan(/"(\w+)"/).flatten.sort.freeze
HELPERS = (VIEW_HELPERS + added_to(Cybertrain::Template::Helpers)).uniq.sort.freeze
# Cybertrain's constants, but for the feature, which no application names.
CONSTANTS = Cybertrain.constants.select { |name| ours?(Cybertrain.const_source_location(name)) }
                      .map { |name| "Cybertrain::#{name}" }.sort - ["Cybertrain::StreamsFeature"]

test "the feature answers the view helpers it says it has" do
  dispatch = File.read("#{ROOT}/cybertrain/template/stream_helpers.rb")[/^      def streams_helper\(.*?^      end/m]
  arms = dispatch.scan(/^ *when ((?:"\w+"(?:,\s*)?)+)/).flatten
  assert_equal VIEW_HELPERS, arms.flat_map { |names| names.scan(/"(\w+)"/).flatten }.sort
end

test "script/check-reserved-names lists the package's names" do
  assert_equal ACTIONS, hotwire_list("HOTWIRE_ACTIONS")
  assert_equal HELPERS, hotwire_list("HOTWIRE_HELPERS")
  assert_equal ASSERTIONS, hotwire_list("HOTWIRE_ASSERTIONS")
end

# The lists hold the framework's names too: of those, no other is a stream's.
test "gen and the generators reserve them" do
  assert_equal HELPERS, Cybertrain::Gen::HelperScan::RESERVED_HELPER_NAMES.grep(/stream|turbo/).sort - ["turbo_frame_tag"]
  assert_equal ASSERTIONS, Cybertrain::Gen::FixtureScan::TAKEN_NAMES.grep(/broadcast|turbo/).sort
  assert_equal ACTIONS, CLI::Templates::ATTACHMENT_RESERVED_ACTIONS.grep(/turbo/).sort
end

test "the catalog has the view helpers, and gen the assertions" do
  row = Cybertrain::FeatureCatalog::ROWS.find { |one| one[6] == "cybertrain-hotwire" }
  assert_equal ["streams", "cybertrain/streams"], row[0, 2]
  assert_equal VIEW_HELPERS, row[2].split.sort
  assert_equal ASSERTIONS, Cybertrain::Gen::TestRequires::HELPERS.find { |one| one[0] == "streams" }[1].split.sort
end

test "cybertrain update looks for the assertions and the constants" do
  # Stream.broadcast is there for an application's own `Stream`, included.
  assert_equal (ASSERTIONS + CONSTANTS + ["Stream.broadcast"]).sort, MOVE[4].split.sort
  assert Cybertrain::Stream.respond_to?(:broadcast)
end

test "cybertrain update knows the package's files" do
  files = Dir.glob("cybertrain/**/*.rb", base: ROOT).map { |path| path.delete_suffix(".rb") }
  files.reject! { |path| path.start_with?("cybertrain/generators/") }
  assert_equal [], files.reject { |path| Migration.package_file?(MOVE, path) }
  assert_equal [], MOVE[3].split - files
end

Cybertrain::Test.run!
