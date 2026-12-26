require "stringio"
require "cybertrain/core/mysql"
require "cybertrain/streams"
require "cybertrain/test"
require "cybertrain/test/client"
require_relative "support/tables"
require_relative "support/services"

# The core with the MySQL adapter and the streams, as an application that
# requires "cybertrain/core/mysql" and "cybertrain/streams" is built, against
# the server CYBERTRAIN_TEST_MYSQL_URL names: it compiles and links no SQLite
# (script/test fails a program that does), the application mounts the
# endpoint, and a broadcast reaches a subscriber through the server's table.
# test/mysql/stream.rb has the streams' own tests.

URL = ENV.fetch("CYBERTRAIN_TEST_MYSQL_URL", "")
if URL.empty?
  puts "skipped: CYBERTRAIN_TEST_MYSQL_URL is not set (script/mysql-dev starts a server)"
  exit 2
end

Stream = Cybertrain::Stream

Cybertrain.logger = Cybertrain::Logger.new(StringIO.new)
CONFIG = Cybertrain.config
CONFIG.env = "test"
CONFIG.database_url = URL
CONFIG.secret_key_base = "streams-entry-secret"
CONFIG.stream_poll_ms = 20
at_exit { MySQLServices.fresh_db(URL, []) }

APP = Cybertrain::Application.new(router: Cybertrain::Router.new, url_resolver: ->(name, args, options) { "/" })
MySQLServices.fresh_db(URL, [])
APP.boot
CLIENT = Cybertrain::Test::Client.new(APP)

test "the program is built with the MySQL adapter and the streams alone" do
  assert_equal "mysql", Cybertrain::DB::Adapter.adapter_name
  assert_equal "streams", Cybertrain::Features.feature_names.join(",")
end

test "a broadcast on MySQL reaches a subscriber of the endpoint" do
  Stream::Poller.start!(CONFIG)
  Stream.broadcast_append_to("alerts", target: "list", html: "one")
  Stream.broadcast_remove_to("alerts", target: "old")
  token = Stream.sign(["alerts"])
  res = CLIENT.get_stream("/cybertrain/stream?s=#{token}", events: 2, headers: { "last-event-id" => "0" })
  Stream::Poller.stop!
  assert_equal 200, res.status
  assert_includes res.body, "<turbo-stream action=\"append\" target=\"list\"><template>one</template></turbo-stream>"
  assert_includes res.body, "<turbo-stream action=\"remove\" target=\"old\"></turbo-stream>"
end

Cybertrain::Test.run!
