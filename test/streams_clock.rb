require "stringio"
require "cybertrain"
require "cybertrain/streams"
require "cybertrain/test"
require "cybertrain/test/client"
require "cybertrain/test/time_now"

# A stream read waits on the monotonic clock, so it ends under freeze_time.
# From CyberTrain's test/clock_sites.rb. SQLite through FFI: the snapshot
# comes from the compiled binary.

Stream = Cybertrain::Stream

Cybertrain.logger = Cybertrain::Logger.new(StringIO.new)
CONFIG = Cybertrain.config
CONFIG.secret_key_base = "c" * 64
CONFIG.stream_ping_interval = 1
CONFIG.stream_poll_ms = 20
Cybertrain::DB.connect(":memory:")
Stream.install!

APP = Stream::Endpoint.new(Cybertrain::SessionStore.new(Cybertrain::Router.new, secret: "clock-sites-secret"), CONFIG)
Stream::Poller.start!(CONFIG)

# A signed stream name, as a page's <turbo-stream-source> carries it.
def token
  list = Array.new(0) { "" }
  list << "clock"
  Stream.sign(list)
end

test "a stream read does not hang under freeze_time" do
  freeze_time
  started = Cybertrain::Clock.monotonic
  res = Cybertrain::Test::Client.new(APP).get_stream("/cybertrain/stream?s=#{token}", events: 1, timeout: 0.3)
  assert_equal 200, res.status
  assert Cybertrain::Clock.monotonic - started < 3.0
end

Cybertrain::Test.run!
Stream::Poller.stop!
