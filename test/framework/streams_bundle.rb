# The broadcast assertions in a bundle, as gen/tests.rb runs an
# application's tests: the messages table is cleared before the broadcast
# floor is read, so a test counts its own broadcasts and not the last
# one's; an action's broadcast and its Turbo Stream answer are asserted
# through IntegrationTest. From CyberTrain's test/test_bundle_fixtures.rb and
# the ArticleStreamsTest of its test/fixtures/test_app. SQLite through FFI:
# the snapshot comes from the compiled binary.
require "cybertrain"
require "cybertrain/streams"
require "cybertrain/test_help/all"
require "cybertrain/test_help/streams"
require "cybertrain/test/bundle"

class StreamsBundleArticle < Cybertrain::Model
  def initialize(id)
    super()
    set_id(id)
    mark_persisted!
  end

  def self.table_name = "articles"
  def model_name = "Article"
end

class StreamsBundleArticlesController < Cybertrain::Controller
  def controller_path = "articles"

  def create
    title = params.require(:article)[:title].to_s
    Cybertrain::Stream.broadcast_append_to("articles", target: "articles", html: title)
    respond_to do |format|
      format.turbo_stream { render turbo_stream: turbo_stream.append("articles", html: title) }
      format.html { redirect_to "/articles/1", status: :see_other }
    end
  end
end

class StreamsBundleFloorTest < ActiveSupport::TestCase
  def test_first
    begin
      assert_broadcasts("posts", 1) { Cybertrain::Stream.broadcast("posts", "first test") }
    end
    nil
  end

  def test_second
    begin
      # The bundle's clear (steps 1-2) runs before the reset hooks (step
      # 3): the floor is read on the emptied messages table, so it is 0,
      # the first test's broadcast is not seen, and this test's own (id 1
      # again) is counted without a block.
      assert_equal 0, Cybertrain::Test.case_message_floor
      assert_no_broadcasts("posts")
      Cybertrain::Stream.broadcast("posts", "second test")
      assert_equal ["second test"], assert_broadcasts("posts", 1)
    end
    nil
  end
end

class ArticleStreamsTest < ActionDispatch::IntegrationTest
  def test_broadcast
    begin
      payloads = assert_broadcasts("articles", 1) do
        post "/articles", params: { article: { title: "Streamed" } }
      end
      assert_includes payloads[0], 'target="articles"'
      assert_includes payloads[0], "Streamed"
    end
    nil
  end

  def test_answer
    begin
      post "/articles", params: { article: { title: "Streamed" } }, headers: { "Accept" => "text/vnd.turbo-stream.html" }
      assert_response :success
      assert_turbo_stream action: "append", target: "articles"
      assert_broadcasts "articles", 1
      assert_no_broadcasts StreamsBundleArticle.new(1)
    end
    nil
  end
end

def bundle_case(i)
  case i
  when 0
    t = StreamsBundleFloorTest.new
    Cybertrain::Test.run_body(t) { t.test_first } if Cybertrain::Test.before_case(t)
    Cybertrain::Test.after_case(t)
  when 1
    t = StreamsBundleFloorTest.new
    Cybertrain::Test.run_body(t) { t.test_second } if Cybertrain::Test.before_case(t)
    Cybertrain::Test.after_case(t)
  when 2
    t = ArticleStreamsTest.new
    Cybertrain::Test.run_body(t) { t.test_broadcast } if Cybertrain::Test.before_case(t)
    Cybertrain::Test.after_case(t)
  when 3
    t = ArticleStreamsTest.new
    Cybertrain::Test.run_body(t) { t.test_answer } if Cybertrain::Test.before_case(t)
    Cybertrain::Test.after_case(t)
  end
  nil
end

def bundle_dispatch = ->(i) { bundle_case(i) }

# gen/tests.rb's hook, for an application without tables of its own.
def clear_hook
  -> {
    Cybertrain::Test::Database.clear!(Array.new(0) { "" })
    nil
  }
end

def bundle_router
  router = Cybertrain::Router.new
  router.post("/articles") { |ctx| StreamsBundleArticlesController.new(ctx).process(:create) { |c| c.create } }
  router
end

DIR = "tmp/streams_bundle"
Dir.mkdir("tmp") unless File.directory?("tmp")
Dir.mkdir(DIR) unless File.directory?(DIR)
DB_PATH = "#{DIR}/test.sqlite3"
ENV["CYBERTRAIN_TEST_DATABASE"] = DB_PATH
CONFIG = Cybertrain::Config.new
CONFIG.env = "test"
CONFIG.database_path = DB_PATH
CONFIG.secret_key_base = "streams-bundle-secret"
CONFIG.views_root = "#{DIR}/views"
CONFIG.public_root = "#{DIR}/public"
CONFIG.log_level = :none
Cybertrain.config = CONFIG
APP = Cybertrain::Test::Bundle.boot(bundle_router, ->(name, args, options) { "/" })
Cybertrain::Test.before_each_bundled(clear_hook)

test "four bundled tests in a row: each counts its own broadcasts" do
  Cybertrain::Test::Bundle.use_table(["test/floor_test.rb", "test/article_streams_test.rb"],
                                     ["test/floor_test.rb", "test/floor_test.rb", "test/article_streams_test.rb", "test/article_streams_test.rb"],
                                     [1, 2, 1, 2],
                                     %w[StreamsBundleFloorTest StreamsBundleFloorTest ArticleStreamsTest ArticleStreamsTest],
                                     ["a broadcast in a block", "the next test's own", "a new article is broadcast",
                                      "a new article answers with a Turbo Stream"],
                                     %w[test_first test_second test_broadcast test_answer])
  Cybertrain::Test::Bundle.capture_output(true)
  status = Cybertrain::Test::Bundle.run!([], bundle_dispatch)
  Cybertrain::Test::Bundle.capture_output(false)
  puts Cybertrain::Test::Bundle.captured_output
  assert_equal 0, status
end

Cybertrain::Test.run!
APP.shutdown
File.delete(DB_PATH) if File.exist?(DB_PATH)
