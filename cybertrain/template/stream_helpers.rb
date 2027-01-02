# Cybertrain::Template::Helpers' stream helpers (turbo-rails' names),
# defined here by reopening the class, for cybertrain/streams: the core's
# helper dispatch (Helpers#helper_call) does not name them, and reaches
# them through StreamsFeature (Feature#feature_helper), which calls
# #streams_helper.
#
#   turbo_stream_from @article, :comments    a <turbo-stream-source>
#   turbo_stream.replace @comment, ...       the template's builder
#   signed_stream_name @article              the token, for hand-written JS
#   stream_source_path @article, mode: "raw" the endpoint URL with the token
#   turbo_stream_action_tag :highlight, target: @article   any <turbo-stream>
#   turbo_refreshes_with method: :morph      a <meta> in the layout's
#                                            <%= yield :head %>, and the other
#                                            settings of Turbo Drive
require "cybertrain/cast"
require "cybertrain/html"
require "cybertrain/key"
require "cybertrain/model"
require "cybertrain/views"
require "cybertrain/stream"
require "cybertrain/turbo"
require "cybertrain/template/helpers"
require "cybertrain/template/form_builder"
require "cybertrain/template/turbo_stream_builder"

module Cybertrain
  module Template
    class Helpers
      # The keywords of the helpers that name streams, of turbo_refreshes_with
      # and of turbo_stream_refresh_tag's own.
      NAME_KEYWORDS = %w[streams]
      PATH_KEYWORDS = %w[streams mode]
      REFRESH_KEYWORDS = %w[method scroll]

      # The `<meta>` of a page setting of Turbo Drive.
      def self.page_meta(name)
        case name
        when "turbo_exempts_page_from_cache" then Turbo.meta("turbo-cache-control", "no-cache")
        when "turbo_exempts_page_from_preview" then Turbo.meta("turbo-cache-control", "no-preview")
        else Turbo.meta("turbo-visit-control", "reload")
        end
      end

      # How the page takes a refresh: `method` is replace or morph, `scroll`
      # reset or preserve.
      def self.refresh_meta(option, value)
        text = FormBuilder.value_text(value)
        known = option == "method" ? %w[replace morph] : %w[reset preserve]
        unless known.include?(text)
          raise ArgumentError, "turbo_refreshes_with #{option}: must be :#{known[0]} or :#{known[1]}, got #{text.inspect}"
        end

        Turbo.meta("turbo-refresh-#{option}", text)
      end

      # The stream helper `name` with the helper dispatch's arguments
      # (StreamsFeature#feature_helper, for the names its feature_helper?
      # answers true for).
      # @return [SafeString, String, TurboStreamBuilder]
      # @api private
      def streams_helper(name, args, kwargs, block, interp, env)
        case name
        when "turbo_stream_from" then turbo_stream_from(args, kwargs)
        when "turbo_stream"
          # The template's builder (`turbo_stream.replace ...`). No method
          # named turbo_stream here: Controller#turbo_stream returns
          # TurboStreams (NAME_HOMES in script/check-reserved-names).
          helper_arity!(name, args, 0, 0)
          helper_no_keywords!(name, kwargs)
          unless block.nil?
            raise CallSyntaxError, "turbo_stream takes no block (turbo_stream.replace \"id\" do ... end does)"
          end

          TurboStreamBuilder.new(self, interp, env)
        when "turbo_stream template"
          # No helper's name: the builder's `template:`, args the view's path
          # and kwargs its locals. In here for the class's private methods, and
          # not a method of its own, whose name applications could not use.
          scope = partial_env(env)
          names = Array.new(0) { "" }
          kwargs.each_key do |given|
            key = Key.string_of(given)
            names << key
            scope[key] = kwargs[given]
          end
          path = FormBuilder.value_text(args[0])
          render_partial_scope(Views.configured_engine.template(path), names, interp, scope, env)
        when "signed_stream_name" then signed_stream_name(name, args, kwargs, NAME_KEYWORDS)
        when "stream_source_path" then stream_source_path(args, kwargs)
        when "turbo_stream_action_tag" then turbo_stream_action_tag(args, kwargs)
        when "turbo_stream_refresh_tag" then turbo_stream_refresh_tag(args, kwargs)
        when "turbo_refreshes_with"
          helper_arity!(name, args, 0, 0)
          helper_keywords!(name, kwargs, REFRESH_KEYWORDS, 0)
          turbo_head(Helpers.refresh_meta("method", kwargs.key?("method") ? kwargs["method"] : "replace"), interp, env)
          turbo_head(Helpers.refresh_meta("scroll", kwargs.key?("scroll") ? kwargs["scroll"] : "reset"), interp, env)
        when "turbo_refresh_method_tag", "turbo_refresh_scroll_tag"
          helper_arity!(name, args, 0, 1)
          helper_no_keywords!(name, kwargs)
          option = name == "turbo_refresh_method_tag" ? "method" : "scroll"
          default = option == "method" ? "replace" : "reset"
          Helpers.refresh_meta(option, args.empty? ? default : args[0])
        when "turbo_exempts_page_from_cache", "turbo_exempts_page_from_preview", "turbo_page_requires_reload"
          helper_arity!(name, args, 0, 0)
          helper_no_keywords!(name, kwargs)
          turbo_head(Helpers.page_meta(name), interp, env)
        when "turbo_exempts_page_from_cache_tag", "turbo_exempts_page_from_preview_tag", "turbo_page_requires_reload_tag"
          helper_arity!(name, args, 0, 0)
          helper_no_keywords!(name, kwargs)
          Helpers.page_meta(name.delete_suffix("_tag"))
        else raise RuntimeError, "undefined helper '#{name}'"
        end
      end

      private

      # turbo_stream_from @article, :comments: a <turbo-stream-source> whose
      # src is the stream endpoint with a signed token for the stream that
      # the arguments name together (Stream.name_for), as in turbo-rails:
      # what broadcast_append_to(@article, :comments, ...) sends to.
      # `streams: ["alerts", [@article, :comments]]` opens several over one
      # connection. Turbo opens it as an EventSource; `ws: true` gives a
      # ws:// (wss:// behind an https proxy) URL instead, built from the
      # request, which Turbo opens as a WebSocket. Other keywords are
      # attributes of the element.
      # The token is in the URL, so a proxy's access log sees it (the
      # framework's own request log writes it as [FILTERED]); anyone holding
      # it can read those streams.
      def turbo_stream_from(args, kwargs)
        # A channel of Rails decides in `subscribed` who may listen. Left
        # out without a word, that check would be gone.
        channel = FormBuilder.value_text(kwargs["channel"])
        unless channel.empty? || channel == "Turbo::StreamsChannel"
          raise ArgumentError, "turbo_stream_from takes no channel: (#{channel}): there are no channel classes. " \
                               "Check who may listen in the action that renders the page, and drop it"
        end
        token = Helpers.stream_token("turbo_stream_from", args, kwargs)
        src = +""
        src << stream_ws_base if kwargs["ws"] == true
        src << Helpers.stream_endpoint_path
        src << "?s="
        src << token
        escaped = Html.escape(src)
        attrs = Helpers.stream_attributes(kwargs, %w[streams ws channel src])
        SafeString.of("<turbo-stream-source src=\"#{escaped}\"#{attrs}></turbo-stream-source>")
      end

      # The signed token naming the stream (or `streams:`, several), for
      # hand-written JavaScript.
      def signed_stream_name(name, args, kwargs, known)
        helper_keywords!(name, kwargs, known, 0)
        Helpers.stream_token(name, args, kwargs)
      end

      def self.stream_token(name, args, kwargs)
        names = Array.new(0) { "" }
        given = kwargs["streams"]
        case given
        when nil
          raise ArgumentError, "#{name} needs at least one stream" if args.empty?

          names << Stream.name_for(args)
        when Array
          raise ArgumentError, "#{name} takes its streams as arguments (one stream) or as streams: (several)" unless args.empty?

          given.each { |one| names << Stream.name_for(one) }
        else raise ArgumentError, "#{name} streams: must be an Array"
        end
        Stream.sign(names)
      end

      # Keywords as attributes, but for those in `skip`. true and false are
      # written out ("true"), as Rails writes them on an element of Turbo.
      def self.stream_attributes(kwargs, skip)
        attrs = Cast.empty_hash
        kwargs.each_key do |key|
          next if skip.include?(key)

          value = kwargs[key]
          case value
          when true then attrs[key] = key == "hidden" ? "hidden" : "true"
          when false then attrs[key] = "false" unless key == "hidden"
          else attrs[key] = value
          end
        end
        Html.tag_attributes(attrs)
      end

      # turbo_stream_action_tag :append, target: "list", template: html, and
      # any other attribute: the element of an action of your own. template:
      # is escaped unless it is a SafeString.
      def turbo_stream_action_tag(args, kwargs)
        helper_arity!("turbo_stream_action_tag", args, 1, 1)
        action = FormBuilder.value_text(args[0])
        bare = action == "remove" || action == "refresh"
        all = kwargs["target"].nil?
        extra = Helpers.stream_attributes(kwargs, %w[target targets template action])
        Turbo.element(action, all ? kwargs["targets"] : kwargs["target"], all, extra,
                      FormBuilder.html_text(kwargs["template"]), !bare)
      end

      # turbo_stream_refresh_tag, and turbo_stream.refresh: `request_id:`
      # is this request's, when Turbo sent it, unless given.
      def turbo_stream_refresh_tag(args, kwargs)
        helper_arity!("turbo_stream.refresh", args, 0, 0)
        id = kwargs.key?("request_id") ? FormBuilder.value_text(kwargs["request_id"]) : Turbo.request_id(@controller)
        extra = id.empty? ? "" : FormBuilder.text_attr("request-id", id)
        extra += Helpers.stream_attributes(kwargs, %w[request_id target targets template action])
        Turbo.element("refresh", nil, false, extra, "", false)
      end

      # Adds a `<meta>` to what the layout's `yield :head` prints.
      def turbo_head(meta, interp, env)
        content_for([:head, meta], nil, interp, env)
        nil
      end

      # The endpoint URL with the token and `mode=json` (or mode: "raw"),
      # for an EventSource or WebSocket written by hand.
      def stream_source_path(args, kwargs)
        mode = kwargs["mode"].nil? ? "json" : lower_text(kwargs["mode"])
        raise ArgumentError, "stream_source_path mode: must be \"json\" or \"raw\", got #{mode.inspect}" unless mode == "json" || mode == "raw"

        token = signed_stream_name("stream_source_path", args, kwargs, PATH_KEYWORDS)
        out = +""
        out << Helpers.stream_endpoint_path
        out << "?s="
        out << token
        out << "&mode="
        out << mode
        out
      end

      def self.stream_endpoint_path
        path = Cybertrain.config.stream_path
        raise ArgumentError, "the stream endpoint is off (Config#stream_path is \"\")" if path.empty?

        path
      end

      # "ws://host" from the request's base URL ("wss://" for https).
      def stream_ws_base
        # Raises OutsideRequest when rendering outside a request (B's rule);
        # the nil check below is the fallback for a bare Helpers.new(nil).
        request_bound!("turbo_stream_from")
        controller = @controller
        raise Views::OutsideRequest, "turbo_stream_from ws: true needs a request" if controller.nil?

        base = controller.request.base_url
        return "wss://#{base.byteslice(8, base.bytesize - 8)}" if base.start_with?("https://")

        "ws://#{base.byteslice(7, base.bytesize - 7)}"
      end
    end
  end
end
