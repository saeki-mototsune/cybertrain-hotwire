require "stringio"
require "cybertrain/db/base"
require "cybertrain/db/mysql"
require "cybertrain/config"
require "cybertrain/stream"
require "cybertrain/test"
require_relative "support/tables"
require_relative "support/services"

# Stream.prune beside a broadcast in an open transaction (it must not wait
# for that row's lock), against the server CYBERTRAIN_TEST_MYSQL_URL names.
# From CyberTrain's test/mysql/callers_fixes.rb.

DB = Cybertrain::DB
Stream = Cybertrain::Stream

Cybertrain.config.secret_key_base = "s" * 64
Cybertrain.logger = Cybertrain::Logger.new(StringIO.new)

URL = ENV.fetch("CYBERTRAIN_TEST_MYSQL_URL", "")
if URL.empty?
  puts "skipped: CYBERTRAIN_TEST_MYSQL_URL is not set (CyberTrain's script/mysql-dev starts a server)"
  exit 2
end

def message_ids
  rows = DB.with { |c| c.execute("SELECT id FROM cybertrain_messages ORDER BY id") }
  rows.map { |r| Cybertrain::Cast.int(r["id"]).to_s }.join(",")
end

# A broadcast kept open in a transaction on a connection of its own: the
# prune, on the pool's, deletes the old rows at once instead of waiting for
# the open row's lock (innodb_lock_wait_timeout, 50 seconds by default:
# the poller, which prunes, would deliver nothing meanwhile). The pool's
# two connections wait one second for a lock here, so the old answer fails
# fast (DB::LockTimeout); the other connection is closed whatever happens,
# which rolls its transaction back.
def prune_beside_open_broadcast
  holder = DB::Connection.new(URL)
  count = 0
  begin
    holder.begin!
    holder.execute("INSERT INTO cybertrain_messages (stream, payload, created_at) VALUES ('a', 'open', 5000)")
    DB.with do |a|
      a.execute("SET SESSION innodb_lock_wait_timeout = 1")
      DB.with { |b| b.execute("SET SESSION innodb_lock_wait_timeout = 1") }
    end
    count = Stream.prune(1000)
    holder.commit!
  ensure
    holder.close
  end
  count
end

test "Stream.prune does not wait for a broadcast in an open transaction" do
  MySQLServices.fresh_db(URL, Array.new(0) { "" })
  Stream.install!
  DB.with do |c|
    c.execute("INSERT INTO cybertrain_messages (stream, payload, created_at) VALUES ('a', 'old', 100)")
    c.execute("INSERT INTO cybertrain_messages (stream, payload, created_at) VALUES ('a', 'old', 100)")
    c.execute("INSERT INTO cybertrain_messages (stream, payload, created_at) VALUES ('a', 'old', 100)")
  end
  # The newest row the prune sees (3, the open 4 is not visible) is kept.
  assert_equal 2, prune_beside_open_broadcast
  assert_equal "3,4", message_ids
  # 4 is committed now and the newest: the old 3 goes.
  assert_equal 1, Stream.prune(1000)
  assert_equal "4", message_ids
  # Nothing old is left: nothing to delete.
  assert_equal 0, Stream.prune(1000)
end

Cybertrain::Test.run!
