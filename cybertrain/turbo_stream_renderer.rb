# Cybertrain::TurboStreams -- what {Controller#turbo_stream} returns in an
# action, turbo-rails' controller-side `turbo_stream`:
#
#   def create
#     @comment = Comment.create(comment_params)
#     render turbo_stream: [
#       turbo_stream.append("comments", partial: "comments/comment", locals: { comment: @comment }),
#       turbo_stream.update("count", html: Comment.count.to_s)
#     ]
#   end
#
# Each action returns the `<turbo-stream>` element as a SafeString
# ({Cybertrain::Turbo} builds it); `render turbo_stream:` sends one or an
# Array of them. A partial is rendered with the controller's helpers and
# instance variables, as `render partial:` would, and found the same way
# ("comment" in the controller's view directory, "comments/comment" in
# another). The arguments are those of a template's `turbo_stream`
# (cybertrain/template/turbo_stream_builder.rb), but for the block.
require "cybertrain/cast"
require "cybertrain/html"
require "cybertrain/key"
require "cybertrain/model"
require "cybertrain/render_options"
require "cybertrain/rendering"
require "cybertrain/turbo"
require "cybertrain/views"
require "cybertrain/template/helpers"

module Cybertrain
  # @api public
  class TurboStreams
    # @param controller [Controller]
    def initialize(controller)
      @controller = controller
    end

    # `<turbo-stream action="replace" target="...">`: the target (a DOM id,
    # a record, whose dom_id it is, or `[record, :prefix]`) replaced by one
    # of the content, the partial and `html:`, or by the record's own
    # partial when none is given.
    # @param target [String, Symbol, Model, Array]
    # @param content [Model, String, SafeString, nil] a record, rendered as
    #   `render @comment` does, or text, escaped unless a {SafeString}
    # @param partial [String] a partial's name, `""` for none
    # @param locals [Hash{Symbol => Object}] the partial's or the template's
    # @param collection [Array] the partial once for each
    # @param as [Symbol, String] the local each is, with `collection:`
    # @param spacer_template [String] a partial between two of them
    # @param template [String] a whole view in place of a partial
    # @param html [String, SafeString, nil]
    # @param method [Symbol, String, nil] `:morph`, for replace and update
    # @return [SafeString]
    # @api public
    def replace(target, content = nil, partial: "", locals: {}, collection: RenderOptions::NONE, as: "",
                spacer_template: "", template: "", html: RenderOptions::NONE, method: nil)
      stream("replace", false, target, content, partial, locals, collection, as, spacer_template, template, html, method)
    end

    # {#replace} for every element a CSS selector finds: `targets="..."`.
    # @return [SafeString]
    # @api public
    def replace_all(target, content = nil, partial: "", locals: {}, collection: RenderOptions::NONE, as: "",
                    spacer_template: "", template: "", html: RenderOptions::NONE, method: nil)
      stream("replace", true, target, content, partial, locals, collection, as, spacer_template, template, html, method)
    end

    # The target's content replaced (see {#replace} for the arguments).
    # @return [SafeString]
    # @api public
    def update(target, content = nil, partial: "", locals: {}, collection: RenderOptions::NONE, as: "",
               spacer_template: "", template: "", html: RenderOptions::NONE, method: nil)
      stream("update", false, target, content, partial, locals, collection, as, spacer_template, template, html, method)
    end

    # {#update} for every element a CSS selector finds: `targets="..."`.
    # @return [SafeString]
    # @api public
    def update_all(target, content = nil, partial: "", locals: {}, collection: RenderOptions::NONE, as: "",
                   spacer_template: "", template: "", html: RenderOptions::NONE, method: nil)
      stream("update", true, target, content, partial, locals, collection, as, spacer_template, template, html, method)
    end

    # Added at the end of the target's content (see {#replace} for the arguments).
    # @return [SafeString]
    # @api public
    def append(target, content = nil, partial: "", locals: {}, collection: RenderOptions::NONE, as: "",
               spacer_template: "", template: "", html: RenderOptions::NONE, method: nil)
      stream("append", false, target, content, partial, locals, collection, as, spacer_template, template, html, method)
    end

    # {#append} for every element a CSS selector finds: `targets="..."`.
    # @return [SafeString]
    # @api public
    def append_all(target, content = nil, partial: "", locals: {}, collection: RenderOptions::NONE, as: "",
                   spacer_template: "", template: "", html: RenderOptions::NONE, method: nil)
      stream("append", true, target, content, partial, locals, collection, as, spacer_template, template, html, method)
    end

    # Added at the start of the target's content (see {#replace} for the arguments).
    # @return [SafeString]
    # @api public
    def prepend(target, content = nil, partial: "", locals: {}, collection: RenderOptions::NONE, as: "",
                spacer_template: "", template: "", html: RenderOptions::NONE, method: nil)
      stream("prepend", false, target, content, partial, locals, collection, as, spacer_template, template, html, method)
    end

    # {#prepend} for every element a CSS selector finds: `targets="..."`.
    # @return [SafeString]
    # @api public
    def prepend_all(target, content = nil, partial: "", locals: {}, collection: RenderOptions::NONE, as: "",
                    spacer_template: "", template: "", html: RenderOptions::NONE, method: nil)
      stream("prepend", true, target, content, partial, locals, collection, as, spacer_template, template, html, method)
    end

    # Inserted before the target (see {#replace} for the arguments).
    # @return [SafeString]
    # @api public
    def before(target, content = nil, partial: "", locals: {}, collection: RenderOptions::NONE, as: "",
               spacer_template: "", template: "", html: RenderOptions::NONE, method: nil)
      stream("before", false, target, content, partial, locals, collection, as, spacer_template, template, html, method)
    end

    # {#before} for every element a CSS selector finds: `targets="..."`.
    # @return [SafeString]
    # @api public
    def before_all(target, content = nil, partial: "", locals: {}, collection: RenderOptions::NONE, as: "",
                   spacer_template: "", template: "", html: RenderOptions::NONE, method: nil)
      stream("before", true, target, content, partial, locals, collection, as, spacer_template, template, html, method)
    end

    # Inserted after the target (see {#replace} for the arguments).
    # @return [SafeString]
    # @api public
    def after(target, content = nil, partial: "", locals: {}, collection: RenderOptions::NONE, as: "",
              spacer_template: "", template: "", html: RenderOptions::NONE, method: nil)
      stream("after", false, target, content, partial, locals, collection, as, spacer_template, template, html, method)
    end

    # {#after} for every element a CSS selector finds: `targets="..."`.
    # @return [SafeString]
    # @api public
    def after_all(target, content = nil, partial: "", locals: {}, collection: RenderOptions::NONE, as: "",
                  spacer_template: "", template: "", html: RenderOptions::NONE, method: nil)
      stream("after", true, target, content, partial, locals, collection, as, spacer_template, template, html, method)
    end

    # `<turbo-stream action="remove" target="...">`.
    # @param target [String, Symbol, Model, Array]
    # @return [SafeString]
    # @api public
    def remove(target)
      Turbo.remove(target)
    end

    # {#remove} for every element a CSS selector finds.
    # @return [SafeString]
    # @api public
    def remove_all(targets)
      Turbo.element("remove", targets, true, "", "", false)
    end

    # `<turbo-stream action="refresh">`: the page reloads itself, unless it
    # is the one that made the request `request_id` names (this one, when
    # Turbo sent it).
    # @param request_id [String, nil] `""` or nil for none
    # @return [SafeString]
    # @api public
    def refresh(request_id: RenderOptions::NONE)
      return Turbo.refresh(request_id: Turbo.request_id(@controller)) unless RenderOptions.given?(request_id)

      Turbo.refresh(request_id: request_id.nil? ? "" : Key.string_of(request_id))
    end

    private

    def stream(action, all, target, content, partial, locals, collection, as, spacer, template, html, method)
      name = all ? "turbo_stream.#{action}_all" : "turbo_stream.#{action}"
      list = RenderOptions.given?(collection)
      given = 0
      given += 1 unless content.nil?
      given += 1 unless partial.empty?
      given += 1 unless template.empty?
      given += 1 if RenderOptions.given?(html) && !html.nil?
      if given > 1
        msg = "#{name} takes one of a content, partial:, template:, html:"
        raise ArgumentError, msg
      end
      if partial.empty? && (list || (template.empty? && !locals.empty?))
        msg = "#{name} #{list ? "collection" : "locals"}: goes with partial:"
        raise ArgumentError, msg
      end
      text = ""
      if !content.nil? then text = content_text(name, content)
      elsif list then text = list_text(partial, locals, collection, Key.string_of(as), spacer)
      elsif !partial.empty? then text = @controller.partial_body(Turbo.partial_name(partial), locals).to_s
      elsif !template.empty? then text = template_text(template, locals)
      elsif RenderOptions.given?(html) then text = Html.content_html(html)
      else text = target_text(target)
      end
      extra = method.nil? ? "" : " method=\"#{Html.escape(Key.string_of(method))}\""
      Turbo.element(action, target, all, extra, text, true)
    end

    def content_text(name, content)
      case content
      when Model then return record_text(content)
      when Array, Hash
        msg = "#{name} takes a record or text as its content (a list: partial: with collection:)"
        raise ArgumentError, msg
      end
      Html.content_html(content)
    end

    def target_text(target)
      case target
      when Model then return record_text(target)
      end
      ""
    end

    def record_text(record)
      no_keywords = Cast.empty_hash
      render_text([record], no_keywords)
    end

    def list_text(partial, locals, collection, as, spacer)
      call = Cast.empty_hash
      call["partial"] = Turbo.partial_name(partial)
      call["collection"] = RenderOptions.records_of(collection)
      call["locals"] = Rendering.stringify_locals(locals)
      call["as"] = as unless as.empty?
      call["spacer_template"] = spacer unless spacer.empty?
      render_text([], call)
    end

    # A template's `render` with these arguments.
    def render_text(args, kwargs)
      helpers = Views.helpers_builder.call(@controller)
      Rendering.helper_render(@controller.class.name, helpers, args, kwargs, @controller.view_env({}))
    end

    def template_text(view, locals)
      engine = Rendering.engine_for(@controller.class.name)
      path = Turbo.view_path(@controller.controller_path, view)
      given = Rendering.stringify_locals(locals)
      env = @controller.view_env(given)
      Template::Helpers.settle_locals(engine.template(path), given.keys, env)
      engine.render(path, env, Views.helpers_builder.call(@controller)).to_s
    end
  end
end
