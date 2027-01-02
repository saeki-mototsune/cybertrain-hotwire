require "cybertrain/db"
require "cybertrain/test"
require "cybertrain/controller"
require "cybertrain/streams"
require "cybertrain/router"
require "cybertrain/app"
require "cybertrain/test/client"

# cybertrain/model links SQLite through FFI, so this program cannot run under
# CRuby: its snapshot comes from the compiled binary (spikes/NOTES.md rule 23).
#
# turbo_frame_tag, the template's turbo_stream builder, and the
# controller's turbo_stream with `render turbo_stream:`. Templates are
# test/fixtures/views/turbo/**; the controller and its route are
# hand-written in the shape gen/controllers.rb and gen/routes.rb emit.

class TurboHelpersArticle < Cybertrain::Model
  def initialize(id, title)
    super()
    set_id(id)
    mark_persisted! if id > 0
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

Cybertrain::Views.configure("test/fixtures/views/turbo", cache: true)

def render_inline(src)
  template = Cybertrain::Template::Template.parse(src, "articles/inline")
  env = { "__template_dir" => [nil, 0, 0.0, "", true][3] }
  env["__template_dir"] = "articles"
  env["article"] = TurboHelpersArticle.new(3, "T & U")
  Cybertrain::Template::Interpreter.new(Cybertrain::Template::Helpers.new(nil)).render(template, env)
end

def render_error(src)
  msg = ""
  begin
    render_inline(src)
  rescue StandardError => e
    msg = e.message
  end
  msg
end

test "turbo_frame_tag with a record and options" do
  html = render_inline("<%= turbo_frame_tag article, src: \"/x?a=1&b=2\", loading: \"lazy\", target: \"_top\" do %><b>in</b><% end %>")
  assert_equal "<turbo-frame id=\"article_3\" src=\"/x?a=1&amp;b=2\" loading=\"lazy\" target=\"_top\"><b>in</b></turbo-frame>", html
  # A String id, no options: no attributes but the id, and no block.
  assert_equal "<turbo-frame id=\"tray\"></turbo-frame>", render_inline("<%= turbo_frame_tag \"tray\" %>")
  # Attributes are escaped once: a SafeString goes in as it is.
  assert_equal "<turbo-frame id=\"a&quot;b\" src=\"&amp;\"></turbo-frame>", render_inline("<%= turbo_frame_tag \"a\\\"b\", src: raw(\"&amp;\") %>")
  # class: and data: as on any tag.
  assert_equal "<turbo-frame id=\"t\" class=\"c\" data-turbo-action=\"advance\"></turbo-frame>",
               render_inline("<%= turbo_frame_tag \"t\", class: \"c\", data: { turbo_action: \"advance\" } %>")
  assert_equal "articles/inline:1: unknown keyword 'lazy' for 'turbo_frame_tag' (known: src, loading, target, class, data)",
               render_error("<%= turbo_frame_tag \"t\", lazy: true %>")
  assert_equal "articles/inline:1: wrong number of arguments for 'turbo_frame_tag' (given 0, expected 1)", render_error("<%= turbo_frame_tag %>")
end

test "turbo_stream.replace with partial and locals, append with html:, remove(target)" do
  html = render_inline("<%= turbo_stream.replace article, partial: \"article\", locals: { article: article } %>")
  assert_equal "<turbo-stream action=\"replace\" target=\"article_3\"><template><p>T &amp; U</p></template></turbo-stream>", html
  html = render_inline("<%= turbo_stream.update \"articles/article\", partial: \"articles/article\", locals: { article: article } %>")
  assert_equal "<turbo-stream action=\"update\" target=\"articles/article\"><template><p>T &amp; U</p></template></turbo-stream>", html
  assert_equal "<turbo-stream action=\"append\" target=\"list\"><template>&lt;b&gt;</template></turbo-stream>",
               render_inline("<%= turbo_stream.append \"list\", html: \"<b>\" %>")
  assert_equal "<turbo-stream action=\"prepend\" target=\"list\"><template><b></template></turbo-stream>",
               render_inline("<%= turbo_stream.prepend \"list\", html: raw(\"<b>\") %>")
  assert_equal "<turbo-stream action=\"remove\" target=\"comment_7\"></turbo-stream>", render_inline("<%= turbo_stream.remove \"comment_7\" %>")
  assert_equal "<turbo-stream action=\"remove\" target=\"article_3\"></turbo-stream>", render_inline("<%= turbo_stream.remove article %>")
  # A block is the content, rendered at once.
  assert_equal "<turbo-stream action=\"before\" target=\"x\"><template><i>T &amp; U</i></template></turbo-stream>",
               render_inline("<%= turbo_stream.before \"x\" do %><i><%= article.title %></i><% end %>")
  assert_equal "<turbo-stream action=\"after\" target=\"x\"><template></template></turbo-stream>",
               render_inline("<%= turbo_stream.after \"x\", html: \"\" %>")
  # The target is escaped once.
  assert_equal "<turbo-stream action=\"remove\" target=\"a&lt;b\"></turbo-stream>", render_inline("<%= turbo_stream.remove \"a<b\" %>")
end

test "turbo_stream refuses a doubled content, and unknown actions and options" do
  doubled = "takes one of a content, a block, partial:, template:, html:"
  assert_equal "articles/inline:1: turbo_stream.replace #{doubled}",
               render_error("<%= turbo_stream.replace \"x\", html: \"a\", partial: \"article\" %>")
  assert_equal "articles/inline:1: turbo_stream.append #{doubled}",
               render_error("<%= turbo_stream.append \"x\", html: \"a\" do %>b<% end %>")
  assert_equal "articles/inline:1: turbo_stream.append_all #{doubled}",
               render_error("<%= turbo_stream.append_all \"x\", \"a\", partial: \"article\" %>")
  assert_equal "articles/inline:1: unknown keyword 'htm' for 'turbo_stream.update' (known: partial, locals, collection, as, spacer_template, template, html, method)",
               render_error("<%= turbo_stream.update \"x\", htm: \"a\" %>")
  assert_equal "articles/inline:1: 'turbo_stream.remove' takes no keyword arguments (given html)",
               render_error("<%= turbo_stream.remove \"x\", html: \"a\" %>")
  assert_equal "articles/inline:1: wrong number of arguments for 'turbo_stream.remove' (given 0, expected 1)",
               render_error("<%= turbo_stream.remove %>")
  assert_equal "articles/inline:1: undefined method 'morph' for turbo_stream", render_error("<%= turbo_stream.morph \"x\" %>")
  assert_equal "", render_inline("<%= turbo_stream %>")
  # html: nil beside a block is not given.
  assert_equal "<turbo-stream action=\"update\" target=\"x\"><template>b</template></turbo-stream>",
               render_inline("<%= turbo_stream.update \"x\", html: nil do %>b<% end %>")
  assert_equal "articles/inline:1: turbo_stream.update locals: goes with partial:",
               render_error("<%= turbo_stream.update \"x\", html: \"a\", locals: { a: 1 } %>")
  assert_equal "articles/inline:1: turbo_stream.update collection: goes with partial:",
               render_error("<%= turbo_stream.update \"x\", collection: [] %>")
  assert_equal "articles/inline:1: turbo_stream.append takes a record or text as its content (a list: partial: with collection:)",
               render_error("<%= turbo_stream.append \"x\", [article] %>")
end

test "a second argument that is text is escaped, unlike in turbo-rails" do
  assert_equal "<turbo-stream action=\"append\" target=\"x\"><template>&lt;b&gt;</template></turbo-stream>",
               render_inline("<%= turbo_stream.append \"x\", \"<b>\" %>")
  assert_equal "<turbo-stream action=\"a&quot;b\"><template>&lt;b&gt;</template></turbo-stream>",
               render_inline("<%= turbo_stream_action_tag \"a\\\"b\", template: \"<b>\" %>")
end

test "a partial's name may start with a slash; a missing view is named" do
  assert_equal "<turbo-stream action=\"update\" target=\"x\"><template><p>T &amp; U</p></template></turbo-stream>",
               render_inline("<%= turbo_stream.update \"x\", partial: \"/articles/article\", locals: { article: article } %>")
  assert_includes render_error("<%= turbo_stream.update \"x\", template: \"none\" %>"), "articles/none.html.erb"
end

test "the page settings refuse what Turbo does not know" do
  assert_equal "articles/inline:1: turbo_refreshes_with method: must be :replace or :morph, got \"merge\"",
               render_error("<% turbo_refreshes_with method: :merge %>")
  assert_equal "articles/inline:1: turbo_refreshes_with scroll: must be :reset or :preserve, got \"keep\"",
               render_error("<%= turbo_refresh_scroll_tag :keep %>")
end

test "a template: sees its locals and the instance variables, not the caller's locals" do
  assert_includes render_error("<%= turbo_stream.update \"x\", template: \"caller\" %>"), "article"
  assert_equal "<turbo-stream action=\"update\" target=\"x\"><template>T &amp; U\n</template></turbo-stream>",
               render_inline("<%= turbo_stream.update \"x\", template: \"caller\", locals: { article: article } %>")
  assert_equal "<turbo-stream action=\"update\" target=\"x\"><template>|true|false|false\n</template></turbo-stream>left",
               render_inline("<%= turbo_stream.update \"x\", template: \"scope\", locals: { title: \"N\" } %><%= @left %>")
  assert_includes render_error("<%= turbo_stream.update \"x\", template: \"note\", locals: { __title: \"N\" } %>"),
                  "'__title' is no name for a local"
end

class TurboHelpersArticlesController < Cybertrain::Controller
  def controller_path = "articles"
  def show
    @article = TurboHelpersArticle.new(3, "T & U")
    render turbo_stream: [
      turbo_stream.replace(@article, partial: "article", locals: { article: @article }),
      turbo_stream.update("count", html: "<2>"),
      turbo_stream.remove("comment_7")
    ]
  end

  def one
    render turbo_stream: turbo_stream.append("list", partial: "articles/article", locals: { article: TurboHelpersArticle.new(4, "Four") }), status: :created
  end

  def plain
    render turbo_stream: "<turbo-stream></turbo-stream>"
  end

  def bad_locals
    render turbo_stream: turbo_stream.prepend("list", partial: "article", locals: {})
  end

  def many
    one = TurboHelpersArticle.new(3, "T & U")
    two = TurboHelpersArticle.new(4, "Four")
    render turbo_stream: [
      turbo_stream.append("list", partial: "articles/row", collection: [one, two], as: :item, spacer_template: "articles/line"),
      turbo_stream.replace([one, :meta], "<b>", method: :morph),
      turbo_stream.prepend("list", two),
      turbo_stream.replace_all(one),
      turbo_stream.update("note", template: "note", locals: { title: "N" }),
      turbo_stream.update("note", template: "options", locals: { size: 2, kind: "k" }),
      turbo_stream.update("note", template: "scope", locals: { title: "N" }),
      turbo_stream.before("list"),
      turbo_stream.after(one, html: nil),
      turbo_stream.update_all(".count", 5),
      turbo_stream.remove([one, :meta]),
      turbo_stream.remove_all(".gone"),
      turbo_stream.refresh,
      turbo_stream.refresh(request_id: nil)
    ]
  end

  def doubled
    render turbo_stream: turbo_stream.before("list", "x", html: "y")
  end

  def html_locals
    render turbo_stream: turbo_stream.after("list", html: "x", locals: { a: 1 })
  end

  def view_assigns
    { "article" => @article }
  end
end

def build_app
  router = Cybertrain::Router.new
  router.add("GET", "/articles/one", "") { |ctx| TurboHelpersArticlesController.new(ctx).process(:one) { |c| c.one } }
  router.add("GET", "/articles/plain", "") { |ctx| TurboHelpersArticlesController.new(ctx).process(:plain) { |c| c.plain } }
  router.add("GET", "/articles/bad_locals", "") { |ctx| TurboHelpersArticlesController.new(ctx).process(:bad_locals) { |c| c.bad_locals } }
  router.add("GET", "/articles/many", "") { |ctx| TurboHelpersArticlesController.new(ctx).process(:many) { |c| c.many } }
  router.add("GET", "/articles/:id", "") { |ctx| TurboHelpersArticlesController.new(ctx).process(:show) { |c| c.show } }
  Cybertrain::App.new(router, public_root: "test/no_such_public_dir", logging: false)
end

client = Cybertrain::Test::Client.new(build_app)

test "render turbo_stream: [..] in a controller sets the content type" do
  res = client.get("/articles/3")
  assert_equal 200, res.status
  assert_equal "text/vnd.turbo-stream.html; charset=utf-8", res.header("content-type")
  assert_equal "<turbo-stream action=\"replace\" target=\"article_3\"><template><p>T &amp; U</p></template></turbo-stream>" \
               "<turbo-stream action=\"update\" target=\"count\"><template>&lt;2&gt;</template></turbo-stream>" \
               "<turbo-stream action=\"remove\" target=\"comment_7\"></turbo-stream>", res.body
  one = client.get("/articles/one")
  assert_equal 201, one.status
  assert_equal "text/vnd.turbo-stream.html; charset=utf-8", one.header("content-type")
  assert_equal "<turbo-stream action=\"append\" target=\"list\"><template><p>Four</p></template></turbo-stream>", one.body
end

test "a controller's builder takes what a template's does" do
  res = client.get("/articles/many", { "X-Turbo-Request-Id" => "r-1" })
  assert_equal 200, res.status
  assert_equal "<turbo-stream action=\"append\" target=\"list\"><template><li>T &amp; U0</li><hr><li>Four1</li></template></turbo-stream>" \
               "<turbo-stream method=\"morph\" action=\"replace\" target=\"meta_article_3\"><template>&lt;b&gt;</template></turbo-stream>" \
               "<turbo-stream action=\"prepend\" target=\"list\"><template><p>Four</p></template></turbo-stream>" \
               "<turbo-stream action=\"replace\" targets=\"#article_3\"><template><p>T &amp; U</p></template></turbo-stream>" \
               "<turbo-stream action=\"update\" target=\"note\"><template><h1>N</h1></template></turbo-stream>" \
               "<turbo-stream action=\"update\" target=\"note\"><template><i>2k</i>\n</template></turbo-stream>" \
               "<turbo-stream action=\"update\" target=\"note\"><template>|true|false|false\n</template></turbo-stream>" \
               "<turbo-stream action=\"before\" target=\"list\"><template></template></turbo-stream>" \
               "<turbo-stream action=\"after\" target=\"article_3\"><template></template></turbo-stream>" \
               "<turbo-stream action=\"update\" targets=\".count\"><template>5</template></turbo-stream>" \
               "<turbo-stream action=\"remove\" target=\"meta_article_3\"></turbo-stream>" \
               "<turbo-stream action=\"remove\" targets=\".gone\"></turbo-stream>" \
               "<turbo-stream request-id=\"r-1\" action=\"refresh\"></turbo-stream>" \
               "<turbo-stream action=\"refresh\"></turbo-stream>", res.body
end

def controller
  ctx = Cybertrain::Context.new(Cybertrain::Request.new("GET", "/articles/x", { "host" => "example.test" }, ""))
  TurboHelpersArticlesController.new(ctx)
end

test "render turbo_stream: refuses a plain String; the controller builder checks its partial and content" do
  msg = ""
  begin
    controller.plain
  rescue ArgumentError => e
    msg = e.message
  end
  assert_equal "render turbo_stream: takes a SafeString or an Array of them (turbo_stream.replace and the others build them), got String", msg
  msg = ""
  begin
    controller.bad_locals
  rescue ArgumentError => e
    msg = e.message
  end
  assert_equal "missing local 'article' for articles/_article.html.erb", msg
  msg = ""
  begin
    controller.doubled
  rescue ArgumentError => e
    msg = e.message
  end
  assert_equal "turbo_stream.before takes one of a content, partial:, template:, html:", msg
  msg = ""
  begin
    controller.html_locals
  rescue ArgumentError => e
    msg = e.message
  end
  assert_equal "turbo_stream.after locals: goes with partial:", msg
end

test "a turbo_stream response carries the headers every response does" do
  c = controller
  c.show
  wire = c.response.to_http.downcase
  assert_includes wire, "content-type: text/vnd.turbo-stream.html; charset=utf-8\r\n"
  assert_includes wire, "permissions-policy: camera=(), microphone=(), geolocation=()\r\n"
  assert_includes wire, "x-content-type-options: nosniff\r\n"
end

Cybertrain::Test.run!
