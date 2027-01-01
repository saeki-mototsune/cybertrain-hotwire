require "cybertrain/html"
require "cybertrain/key"
require "cybertrain/model"

module Cybertrain
  # Turbo Stream elements (turbo-rails' `turbo_stream.replace` and the
  # rest), built in Ruby: what {Stream.broadcast_replace_to} and friends
  # send, and what an action can answer with for a
  # `text/vnd.turbo-stream.html` request.
  #
  #   Cybertrain::Turbo.replace(article, Cybertrain::Html.safe("<p>x</p>"))
  #   # => <turbo-stream action="replace" target="article_12"><template><p>x</p></template></turbo-stream>
  #
  # A target is a DOM id String, or a record, whose DOM id is its snake-cased
  # model name and id (`article_12`); `[article, :comments]` is its dom_id
  # with a prefix (`comments_article_12`). The HTML is escaped unless it is a
  # {SafeString}.
  # @api public
  module Turbo
    # @return [SafeString]
    # @api public
    def self.replace(target, html) = Turbo.action("replace", target, html)

    # @return [SafeString]
    # @api public
    def self.update(target, html) = Turbo.action("update", target, html)

    # @return [SafeString]
    # @api public
    def self.append(target, html) = Turbo.action("append", target, html)

    # @return [SafeString]
    # @api public
    def self.prepend(target, html) = Turbo.action("prepend", target, html)

    # @return [SafeString]
    # @api public
    def self.before(target, html) = Turbo.action("before", target, html)

    # @return [SafeString]
    # @api public
    def self.after(target, html) = Turbo.action("after", target, html)

    # `<turbo-stream action="remove" target="...">`, no template.
    # @return [SafeString]
    # @api public
    def self.remove(target) = Turbo.element("remove", target, false, "", "", false)

    # `<turbo-stream action="refresh">`: the page reloads itself. Turbo
    # leaves out a refresh whose `request_id` is one of its own page's
    # requests: that page has the change already.
    # @param request_id [String] `""` for none
    # @return [SafeString]
    # @api public
    def self.refresh(request_id: "")
      extra = request_id.empty? ? "" : " request-id=\"#{Html.escape(request_id)}\""
      Turbo.element("refresh", nil, false, extra, "", false)
    end

    def self.action(name, target, html)
      Turbo.element(name, target, false, "", Html.out(html), true)
    end

    # One `<turbo-stream>`, its attributes in turbo-rails' order.
    # @param target [Model, Array, Symbol, String, nil] nil for no attribute
    # @param all [Boolean] `targets`, a CSS selector, in place of `target`
    # @param extra [String] more attributes as HTML, each with its space
    # @param content [String] HTML
    # @param template [Boolean] whether there is a `<template>`
    # @return [SafeString]
    # @api private
    def self.element(name, target, all, extra, content, template)
      out = +"<turbo-stream"
      out << extra
      out << " action=\""
      out << Html.escape(name)
      out << "\""
      unless target.nil?
        out << (all ? " targets=\"" : " target=\"")
        out << Html.escape(all ? Turbo.selector_text(target) : Turbo.target_text(target))
        out << "\""
      end
      out << ">"
      if template
        out << "<template>"
        out << content
        out << "</template>"
      end
      out << "</turbo-stream>"
      SafeString.of(out)
    end

    # The DOM id a target names: "article_12" for a record ("admin_user_3"
    # for an Admin::User), "comments_article_12" for `[article, :comments]`:
    # the ids `dom_id` prints in a template, so a broadcast finds the element
    # the page rendered. Anything else is the id itself.
    # @api private
    def self.target_text(target)
      id = Turbo.record_id(target)
      return id unless id.empty?

      case target
      when Array then Turbo.words(target)
      else target.to_s
      end
    end

    # What `targets` selects: a record by its id ("#article_12"), else the
    # selector as it is.
    # @api private
    def self.selector_text(target)
      id = Turbo.record_id(target)
      id.empty? ? Turbo.target_text(target) : "##{id}"
    end

    # The dom_id of a record, or of a list that starts with one; "" else.
    # @api private
    def self.record_id(target)
      case target
      when Cybertrain::Model then return Html.dom_id(target, "")
      when Array
        return "" if target.empty? || target.size > 2

        first = target[0]
        prefix = target.size > 1 ? Key.string_of(target[1]) : ""
        case first
        when Cybertrain::Model then return Html.dom_id(first, prefix)
        end
      end
      ""
    end

    # An Array as an attribute's value, as Rails writes it.
    # @api private
    def self.words(list)
      parts = Array.new(0) { "" }
      list.each { |item| parts << Key.string_of(item) }
      parts.join(" ")
    end

    # Rails reads "/cards/meta" and "cards/meta" as one partial.
    # @api private
    def self.partial_name(name)
      name.start_with?("/") ? name.delete_prefix("/") : name
    end

    # The file of a view: "show" is one of `dir`'s.
    # @api private
    def self.view_path(dir, name)
      name.include?("/") ? Turbo.partial_name(name) : "#{dir}/#{name}"
    end

    # The id Turbo gave the request `controller` answers, "" without one.
    # @api private
    def self.request_id(controller)
      return "" if controller.nil?

      controller.request.header("X-Turbo-Request-Id").to_s
    end

    # A `<meta>` that configures Turbo Drive for the page.
    # @api private
    def self.meta(name, content)
      SafeString.of("<meta name=\"#{name}\" content=\"#{content}\">")
    end
  end
end
