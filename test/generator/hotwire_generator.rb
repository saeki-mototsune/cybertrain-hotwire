require "cybertrain/test"
require "tmpdir"
require "fileutils"
require "stringio"
require "cybertrain/cli"
require_relative "../../cybertrain/generators/hotwire_generator"

# `cybertrain generate hotwire`: what it edits, leaves alone and refuses, in
# applications `cybertrain new` wrote. script/generator-test runs it, with a
# checkout of CyberTrain on the load path.

# A file:// tree laid out as jsDelivr serves packages, so no network is used.
CDN = Dir.mktmpdir("hotwire-generator-cdn")
ENV["CYBERTRAIN_IMPORTMAP_CDN"] = "file://#{CDN}"
FileUtils.mkdir_p(File.join(CDN, "@hotwired/turbo@latest"))
File.write(File.join(CDN, "@hotwired/turbo@latest/package.json"), "{ \"name\": \"@hotwired/turbo\", \"version\": \"8.0.12\" }\n")
at_exit { FileUtils.remove_entry(CDN) }

STREAMS = "require \"cybertrain/streams\""
IMPORT = "import \"@hotwired/turbo\""
PIN = "pin \"@hotwired/turbo\", to: \"file://#{CDN}/@hotwired/turbo@8.0.12/+esm\""
SCRIPT = "app/javascript/application.js"

# What the block prints.
def capture
  before = $stdout
  $stdout = StringIO.new
  yield
  $stdout.string
ensure
  $stdout = before
end

# Runs the block where Turbo cannot be fetched.
def offline
  cdn = ENV["CYBERTRAIN_IMPORTMAP_CDN"]
  ENV["CYBERTRAIN_IMPORTMAP_CDN"] = "file:///nowhere"
  yield
ensure
  ENV["CYBERTRAIN_IMPORTMAP_CDN"] = cdn
end

# An application `cybertrain new` wrote.
class Shop
  def initialize(root)
    @root = root
  end

  def put(path, text) = File.write(File.join(@root, path), text)
  def delete(path) = File.delete(File.join(@root, path))
  def read(path) = File.read(File.join(@root, path))

  # The file's lines that are code with `text` in them.
  def lines(path, text) = read(path).lines.map(&:chomp).select { |line| line.include?(text) && !line.match?(%r{\A\s*(#|//)}) }

  def snapshot
    paths = Dir.glob("**/*", File::FNM_DOTMATCH, base: @root).select { |path| File.file?(File.join(@root, path)) }
    paths.sort.to_h { |path| [path, read(path)] }
  end

  # Runs the generator and answers what it printed.
  def generate(*args)
    capture { Cybertrain::Generators::HotwireGenerator.new(@root, args).generate }
  end

  # The message it refuses with, having changed nothing.
  def refusal(*args)
    before = snapshot
    generate(*args)
    "not refused"
  rescue Cybertrain::CLI::InvalidArgument => e
    before == snapshot ? e.message : "changed the application: #{e.message}"
  end
end

def shop(database = "sqlite")
  Dir.mktmpdir("hotwire-generator") do |dir|
    capture { Dir.chdir(dir) { Cybertrain::CLI::NewApp.create("shop", "{ path = \"../cybertrain\" }", database) } }
    yield Shop.new(File.join(File.realpath(dir), "shop"))
  end
end

test "a new application loads the streams and Turbo" do
  shop do |app|
    before = app.snapshot
    app.generate
    ["bin/shop.rb", "bin/db.rb"].each do |path|
      assert_equal 1, app.lines(path, STREAMS).size
      refute app.read(path).include?("# #{STREAMS}")
    end
    assert_equal "#{before["config/importmap.rb"]}#{PIN}\n", app.read("config/importmap.rb")
    assert_equal before[SCRIPT].sub("// #{IMPORT}", IMPORT), app.read(SCRIPT)
    changed = app.snapshot.reject { |path, text| before[path] == text }.keys
    assert_equal ["app/javascript/application.js", "bin/db.rb", "bin/shop.rb", "config/importmap.rb"], changed
  end
end

test "run again it changes nothing" do
  shop do |app|
    app.generate
    before = app.snapshot
    app.generate
    assert_equal before, app.snapshot
  end
end

test "an application with a pin of its own keeps it, and nothing is fetched" do
  shop do |app|
    own = "#{app.read("config/importmap.rb")}pin '@hotwired/turbo', to: \"turbo.min.js\", preload: false\n"
    app.put("config/importmap.rb", own)
    offline { app.generate }
    assert_equal own, app.read("config/importmap.rb")
    assert_equal [IMPORT], app.lines(SCRIPT, "@hotwired/turbo")
  end
end

# `require "cybertrain"` and "cybertrain/mysql" load the framework's own
# subsystems, which the streams are not.
test "the line is added under an entry that loads every subsystem" do
  shop("mysql") do |app|
    app.generate
    ["bin/shop.rb", "bin/db.rb"].each do |path|
      assert_includes app.read(path), "\nrequire \"cybertrain/mysql\"\n#{STREAMS}\n"
    end
  end
  shop do |app|
    app.put("bin/shop.rb", "require 'cybertrain'\nrequire_relative \"../config/app\"\n")
    app.generate
    assert_equal "require 'cybertrain'\n#{STREAMS}\nrequire_relative \"../config/app\"\n", app.read("bin/shop.rb")
  end
end

test "the import goes before the others when the commented line is gone" do
  shop do |app|
    app.put(SCRIPT, "// Mine.\nimport {\n  start\n} from \"chart\"\nstart()\n")
    app.generate
    assert_equal "// Mine.\n#{IMPORT}\nimport {\n  start\n} from \"chart\"\nstart()\n", app.read(SCRIPT)
  end
  shop do |app|
    app.put(SCRIPT, "console.log(1)")
    app.generate
    assert_equal "#{IMPORT}\nconsole.log(1)", app.read(SCRIPT)
  end
end

test "an import of its own stays" do
  ["import * as Turbo from '@hotwired/turbo';\n", "import {\n  cache\n} from \"@hotwired/turbo\"\n",
   # No comment starts inside a string.
   "const base = \"https://example.com/*\"\nimport \"@hotwired/turbo\"\n"].each do |own|
    shop do |app|
      app.put(SCRIPT, own)
      app.generate
      assert_equal own, app.read(SCRIPT)
    end
  end
end

# What application.js, holding `text`, is after the generator ran.
def script_after(text)
  shop do |app|
    app.put(SCRIPT, text)
    app.generate
    return app.read(SCRIPT)
  end
end

test "an import in a one-line block comment is not an import" do
  assert_equal "#{IMPORT}\n/* #{IMPORT} */\nstart()\n", script_after("/* #{IMPORT} */\nstart()\n")
end

test "an import in a block comment of many lines is not an import" do
  own = "/*\nLater:\n#{IMPORT}\n*/\nstart()\n"
  assert_equal "#{IMPORT}\n#{own}", script_after(own)
end

test "an import after // on a line of code is not an import" do
  assert_equal "#{IMPORT}\nstart() // #{IMPORT}\n", script_after("start() // #{IMPORT}\n")
end

test "a new import does not land in a comment" do
  assert_equal "/*\nimport \"old\"\n*/\n#{IMPORT}\nimport \"chart\"\n", script_after("/*\nimport \"old\"\n*/\nimport \"chart\"\n")
  own = "/*\n// #{IMPORT}\n*/\nstart()\n"
  assert_equal "#{IMPORT}\n#{own}", script_after(own)
end

test "without bin/NAME.rb the line to add is printed" do
  shop do |app|
    app.delete("bin/shop.rb")
    out = app.generate
    assert_includes out, "bin/shop.rb not found: add #{STREAMS} "
    assert_equal 1, app.lines("bin/db.rb", STREAMS).size
  end
end

test "without application.js the line to add is printed" do
  shop do |app|
    app.delete(SCRIPT)
    out = app.generate
    assert_includes out, "#{SCRIPT} not found: add #{IMPORT} "
    assert_equal 1, app.lines("bin/shop.rb", STREAMS).size
  end
end

test "it refuses before it changes anything" do
  shop do |app|
    assert_equal "usage: cybertrain generate hotwire", app.refusal("turbo")
    app.delete("config/importmap.rb")
    assert_includes app.refusal, "config/importmap.rb not found"
  end
end

test "a Turbo that cannot be fetched leaves the files as they were" do
  shop do |app|
    offline { assert_includes app.refusal, "could not fetch @hotwired/turbo@latest/package.json" }
  end
end

Cybertrain::Test.run!
