# Changelog

## 0.2.1 (2027-01-02)

Needs CyberTrain's main of 2027-01-02 (its pull request #627).

- **Fixed:** `turbo_stream`'s `template:` with `locals:` in a template raised
  `undefined helper` for the local with that CyberTrain.
- **Changed:** the view `template:` names sees its `locals:` and the instance
  variables, as in Rails, and no longer the locals of the template that
  renders it: pass what it uses in `locals:`. An instance variable it sets
  reaches the rest of the page.
- A `locals:` comment with `**options`, and `local_assigns`, work in such a
  view, in templates and in controllers.

## 0.2.0 (2027-01-01)

What a Rails application writes with turbo-rails 2.0.23 gives the same HTML
here.

- **Changed:** several arguments of `turbo_stream_from`, `signed_stream_name`
  and `stream_source_path` name one stream together, as in turbo-rails:
  `turbo_stream_from @room, :messages` opens `"rooms:1:messages"`. Before,
  each was a stream of its own: write `turbo_stream_from streams: [a, b]` for
  that. Left as it was, such a page gets no more updates, and nothing says so.
- **Changed:** `turbo_stream_from` with a `channel:` of the application's own
  raises (it was ignored, and the channel's check with it); other keywords are
  attributes of the element.
- The `broadcast_*_to` methods take the same arguments:
  `broadcast_append_to(@room, :messages, target: "messages", ...)`, and
  `Stream.name_for` and the broadcast assertions take a list.
- `turbo_stream` in templates and controllers: a second argument (a record,
  rendered with its partial, or text, escaped unless it is a `SafeString`),
  `method: :morph`, `collection:` with `as:` and `spacer_template:`,
  `template:`, `[@card, :meta]` as a target, the `_all` actions and `refresh`.
  **Changed:** with no content at all an action no longer raises: a record is
  its own partial, anything else an empty `<template>`.
- New helpers: `turbo_stream_action_tag`, `turbo_stream_refresh_tag`,
  `turbo_refreshes_with`, `turbo_exempts_page_from_cache`,
  `turbo_exempts_page_from_preview`, `turbo_page_requires_reload`, and the
  `_tag` form of each.

## 0.1.0 (2026-12-27)

- Turbo Streams, which CyberTrain held until 0.7.0: broadcasts, the stream
  endpoint (SSE and WebSocket), `turbo_stream_from` and the `turbo_stream`
  builder, under the same `require "cybertrain/streams"`, and the broadcast
  assertions under `cybertrain/test_help/streams`.
- `cybertrain generate hotwire`.
