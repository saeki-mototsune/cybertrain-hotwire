# Cybertrain::Template::TurboStreamBuilder -- what `turbo_stream` is in a
# template (turbo-rails' `turbo_stream.replace` and the rest):
#
#   <%= turbo_stream.replace @comment, partial: "comments/comment", locals: { comment: @comment } %>
#   <%= turbo_stream.append "comments", html: "<li>x</li>" %>      (escaped: not a SafeString)
#   <%= turbo_stream.update "count" do %><%= @count %><% end %>
#   <%= turbo_stream.remove @comment %>
#
#   <%= turbo_stream.replace([@card, :meta], partial: "cards/meta", locals: { card: @card }, method: :morph) %>
#   <%= turbo_stream.append "comments", partial: "comments/comment", collection: @comments %>
#   <%= turbo_stream.append "comments", @comment %>               (its comments/_comment)
#   <%= turbo_stream.update_all ".count", @count %>
#   <%= turbo_stream.refresh %>
#
# replace, update, append, prepend, before and after take a target (a DOM
# id, a record, whose dom_id it is, or `[record, :prefix]`) and its content:
# a second argument (a record is its partial; text is escaped unless it is a
# SafeString, where turbo-rails writes it as it is), a block, `partial:`
# (with what `render partial:` takes beside it), `template:` (a whole view,
# with `locals:`) or `html:`. With none of them a record target is its own
# partial, and any other's content is empty. `method:` is :morph, for replace
# and update. Each has an `_all` form, whose target is a CSS selector (or a
# record, its id); remove takes the target alone. Each returns the
# `<turbo-stream>` element as a SafeString ({Cybertrain::Turbo} builds it).
#
# The interpreter hands `turbo_stream.x` to Helpers#call_object_method,
# which calls helper_object_call here, as for any HelperObject (Spinel has
# no `send`: the actions are a `case`). A block is rendered by the helpers before the call and arrives
# as its output, so the builder never holds one (spikes/NOTES.md rule 88).
require "cybertrain/cast"
require "cybertrain/html"
require "cybertrain/model"
require "cybertrain/turbo"
require "cybertrain/views"
require "cybertrain/template/form_builder"
require "cybertrain/template/helper_object"

module Cybertrain
  module Template
    # @api public
    class TurboStreamBuilder < HelperObject
      # The keywords of the actions that carry content, and those of them
      # that go to `render` with `partial:`.
      KEYWORDS = %w[partial locals collection as spacer_template template html method]
      PARTIAL_KEYWORDS = %w[partial locals collection as spacer_template]

      # helpers: the Template::Helpers rendering the template; interp and
      # env: the template's, for partials.
      def initialize(helpers, interp, env)
        @helpers = helpers
        @interp = interp
        @env = env
      end

      # `turbo_stream.replace(target, partial:, locals:, html:)` and the
      # other actions, without a block (HelperObject's entry, from
      # Helpers#call_object_method).
      # @return [SafeString]
      def helper_object_call(name_sym, args, kwargs)
        build(name_sym, args, kwargs, "", false)
      end

      # The same with a block, whose output (`content`) is the element's
      # content.
      # @return [SafeString]
      def helper_object_call_with_block(name_sym, args, kwargs, content)
        build(name_sym, args, kwargs, content, true)
      end

      # `<%= turbo_stream %>` alone prints nothing.
      def to_s = ""

      private

      def build(name_sym, args, kwargs, content, has_block)
        case name_sym
        when :replace then stream("replace", false, args, kwargs, content, has_block)
        when :replace_all then stream("replace", true, args, kwargs, content, has_block)
        when :update then stream("update", false, args, kwargs, content, has_block)
        when :update_all then stream("update", true, args, kwargs, content, has_block)
        when :append then stream("append", false, args, kwargs, content, has_block)
        when :append_all then stream("append", true, args, kwargs, content, has_block)
        when :prepend then stream("prepend", false, args, kwargs, content, has_block)
        when :prepend_all then stream("prepend", true, args, kwargs, content, has_block)
        when :before then stream("before", false, args, kwargs, content, has_block)
        when :before_all then stream("before", true, args, kwargs, content, has_block)
        when :after then stream("after", false, args, kwargs, content, has_block)
        when :after_all then stream("after", true, args, kwargs, content, has_block)
        when :remove then remove_stream("remove", args, kwargs, has_block)
        when :remove_all then remove_stream("remove_all", args, kwargs, has_block)
        when :refresh then refresh_stream(args, kwargs, has_block)
        else
          msg = "undefined method '#{name_sym}' for turbo_stream"
          raise ArgumentError, msg
        end
      end

      def stream(action, all, args, kwargs, content, has_block)
        name = all ? "turbo_stream.#{action}_all" : "turbo_stream.#{action}"
        Helpers.helper_arity!(name, args, 1, 2)
        Helpers.helper_keywords!(name, kwargs, KEYWORDS, 0)
        positional = args.size > 1 && !args[1].nil?
        check_content!(name, kwargs, positional, has_block)
        html = ""
        if positional then html = content_html(name, args[1])
        elsif has_block then html = content
        elsif kwargs.key?("partial") then html = partial_content(name, kwargs)
        elsif kwargs.key?("template")
          html = template_content(FormBuilder.value_text(kwargs["template"]), locals_of(name, kwargs))
        elsif kwargs.key?("html") then html = FormBuilder.html_text(kwargs["html"])
        else html = target_content(args[0])
        end
        extra = kwargs["method"].nil? ? "" : FormBuilder.text_attr("method", kwargs["method"])
        Turbo.element(action, args[0], all, extra, html, true)
      end

      # One content at most, and the options of `partial:` with it only.
      # `html: nil` beside another content counts as not given.
      def check_content!(name, kwargs, positional, has_block)
        given = 0
        given += 1 if positional
        given += 1 if has_block
        given += 1 if kwargs.key?("partial")
        given += 1 if kwargs.key?("template")
        given += 1 if kwargs.key?("html") && !kwargs["html"].nil?
        if given > 1
          msg = "#{name} takes one of a content, a block, partial:, template:, html:"
          raise ArgumentError, msg
        end
        return nil if kwargs.key?("partial")

        PARTIAL_KEYWORDS.each do |key|
          next if !kwargs.key?(key) || (key == "locals" && kwargs.key?("template"))

          msg = "#{name} #{key}: goes with partial:"
          raise ArgumentError, msg
        end
        nil
      end

      # The second argument: a record's partial, or text.
      def content_html(name, value)
        case value
        when Cybertrain::Model then return record_content(value)
        when Array, Hash
          msg = "#{name} takes a record or text as its content (a list: partial: with collection:)"
          raise ArgumentError, msg
        end
        FormBuilder.html_text(value)
      end

      def target_content(target)
        case target
        when Cybertrain::Model then return record_content(target)
        end
        ""
      end

      # `render @comment`.
      def record_content(record)
        no_keywords = Cast.empty_hash
        FormBuilder.value_text(@helpers.helper_call("render", [record], no_keywords, nil, @interp, @env))
      end

      # `render partial:`, with the keywords given here.
      def partial_content(name, kwargs)
        partial = Turbo.partial_name(FormBuilder.value_text(kwargs["partial"]))
        unless kwargs.key?("collection")
          return @helpers.partial_html(partial, locals_of(name, kwargs), @interp, @env).to_s
        end

        given = Cast.empty_hash
        PARTIAL_KEYWORDS.each { |key| given[key] = kwargs[key] if kwargs.key?(key) }
        given["partial"] = partial
        given["locals"] = locals_of(name, kwargs)
        given["collection"] = [] if given["collection"].nil?
        FormBuilder.value_text(@helpers.helper_call("render", [], given, nil, @interp, @env))
      end

      # A whole view, "messages/show" or one of this directory's, without a
      # layout. It sees what a partial here would.
      def template_content(view, locals)
        dir = FormBuilder.value_text(@env["__template_dir"])
        found = Views.configured_engine.template(Turbo.view_path(dir, view))
        names = Array.new(0) { "" }
        locals.each_key { |key| names << key }
        Helpers.check_locals(found, names)
        scope = @env.dup
        names.each { |key| scope[key] = locals[key] }
        html = @interp.render(found, scope)
        scope.each_key { |key| @env[key] = scope[key] if key.start_with?("__content_") }
        html.to_s
      end

      def remove_stream(action, args, kwargs, has_block)
        name = "turbo_stream.#{action}"
        Helpers.helper_arity!(name, args, 1, 1)
        Helpers.helper_no_keywords!(name, kwargs)
        raise ArgumentError, "#{name} takes no block" if has_block

        Turbo.element("remove", args[0], action == "remove_all", "", "", false)
      end

      def refresh_stream(args, kwargs, has_block)
        raise ArgumentError, "turbo_stream.refresh takes no block" if has_block

        @helpers.streams_helper("turbo_stream_refresh_tag", args, kwargs, nil, @interp, @env)
      end

      # locals: as a Hash with String keys (a template's Hash literal has
      # them); none is an empty one.
      def locals_of(name, kwargs)
        given = kwargs["locals"]
        case given
        when Hash then return given
        when nil
          return Cast.empty_hash
        end
        msg = "#{name} locals: must be a Hash"
        raise ArgumentError, msg
      end
    end
  end
end
