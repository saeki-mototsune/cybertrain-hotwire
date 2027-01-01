# The templates of test/fixtures/turbo_rails.templates give the HTML that
# turbo-rails gives for them (test/fixtures/turbo_rails.html, which
# script/turbo-rails-snapshot writes).
require "cybertrain/db"
require "cybertrain/test"
require "cybertrain/streams"

class SnapshotArticle < Cybertrain::Model
  def initialize(id, title)
    super()
    set_id(id)
    mark_persisted!
    @title = title
  end

  def model_name = "Article"

  def read_attribute(name)
    case name
    when :id then @id
    when :title then @title
    else nil
    end
  end

  def title = @title
end

Cybertrain::Views.configure("test/fixtures/views/rails", cache: true)

def rendered(line)
  template = Cybertrain::Template::Template.parse(line, "articles/inline")
  env = { "__template_dir" => [nil, 0, 0.0, "", true][3] }
  env["__template_dir"] = "articles"
  env["article"] = SnapshotArticle.new(3, "T & U")
  env["two"] = SnapshotArticle.new(4, "Four")
  Cybertrain::Template::Interpreter.new(Cybertrain::Template::Helpers.new(nil)).render(template, env)
end

test "every template renders as in turbo-rails" do
  templates = File.read("test/fixtures/turbo_rails.templates").split("\n")
  expected = File.read("test/fixtures/turbo_rails.html").split("\n")
  assert_equal templates.size, expected.size
  i = 0
  while i < templates.size
    assert_equal "#{templates[i]}\n#{expected[i]}", "#{templates[i]}\n#{rendered(templates[i])}"
    i += 1
  end
end

Cybertrain::Test.run!
