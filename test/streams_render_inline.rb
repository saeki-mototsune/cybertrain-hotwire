require "tmpdir"
require "cybertrain/db"
require "cybertrain/test"
require "cybertrain/test/views"
require "cybertrain/test/select"
require "cybertrain/controller"
require "cybertrain/streams"

# assert_select over what the template's turbo_stream builder renders
# through render_inline. From CyberTrain's test/test_render_inline.rb.
# SQLite through FFI: the snapshot comes from the compiled binary.

class StreamsRenderInlineArticle < Cybertrain::Model
  def initialize(id)
    super()
    set_id(id)
    mark_persisted!
  end

  def model_name = "Article"
end

ROOT = Dir.mktmpdir("cybertrain-streams-render-inline")
Dir.mkdir("#{ROOT}/articles")
File.write("#{ROOT}/articles/_item.html.erb", "<%# locals: (article:) %>\n<body><%= turbo_stream.replace article, html: \"<b>new</b>\" %></body>")
at_exit do
  File.delete("#{ROOT}/articles/_item.html.erb")
  Dir.rmdir("#{ROOT}/articles")
  Dir.rmdir(ROOT)
end
Cybertrain::Views.configure(ROOT, cache: true)

test "render_inline renders the builder's element, its html: escaped" do
  render_inline(partial: "articles/item", locals: { article: StreamsRenderInlineArticle.new(3) })
  assert_select "turbo-stream[action=replace][target=article_3] > template", text: "<b>new</b>"
  assert_select "turbo-stream b", false
end

Cybertrain::Test.run!
