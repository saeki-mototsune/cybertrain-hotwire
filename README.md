# cybertrain-hotwire

Turbo Streams for [CyberTrain](https://github.com/saeki-mototsune/CyberTrain)
applications: broadcasts to the pages that are open, over SSE or WebSocket,
and the `<turbo-stream>` elements of [Turbo](https://turbo.hotwired.dev). It
is a spin package, compiled into the application that depends on it.

```sh
cybertrain spin add cybertrain-hotwire --git https://github.com/saeki-mototsune/cybertrain-hotwire --ref v0.2.1
cybertrain generate hotwire
```

It needs CyberTrain 0.7.0 or newer. Older releases hold these files
themselves and need no package.

`cybertrain generate hotwire` makes these edits, and leaves what is there
already as it is:

| File | |
| --- | --- |
| `bin/NAME.rb`, `bin/db.rb` | `require "cybertrain/streams"` |
| `config/importmap.rb` | the pin of `@hotwired/turbo`, as `cybertrain importmap pin` writes it (it asks jsDelivr for the latest release) |
| `app/javascript/application.js` | `import "@hotwired/turbo"` |

The require line is needed beside `require "cybertrain"` and
`require "cybertrain/mysql"` too: they load the framework's own subsystems,
not this one.

## Using it

A page subscribes, and an action broadcasts to it:

```erb
<%= turbo_stream_from @article %>
<div id="comments"><%= render @article.comments %></div>
```

```ruby
Cybertrain::Stream.broadcast_append_to(@article, target: "comments",
                                       partial: "comments/comment", locals: { comment: @comment })
```

An action answers a form Turbo submitted with
`render turbo_stream: turbo_stream.replace(@comment, partial: "comments/comment", locals: { comment: @comment })`.
The builder takes what turbo-rails' does, in an action and in a
`*.turbo_stream.erb` template:

```erb
<%= turbo_stream.append "comments", @comment %>
<%= turbo_stream.append "comments", partial: "comments/comment", collection: @comments %>
<%= turbo_stream.replace([@card, :meta], partial: "cards/meta", locals: { card: @card }, method: :morph) %>
<%= turbo_stream.update_all ".unread-count", @count %>
<%= turbo_stream.refresh %>
<%= turbo_stream_action_tag :highlight, target: @comment %>
```

Text given as the second argument is escaped unless it is a `SafeString`;
turbo-rails writes it as it is.

Several arguments name one stream together, on both sides:

```erb
<%= turbo_stream_from @room, :messages %>
```

```ruby
Cybertrain::Stream.broadcast_append_to(@room, :messages, target: "messages", partial: "messages/message",
                                       locals: { message: @message })
```

`turbo_stream_from streams: ["alerts", [@room, :messages]]` opens several
streams over one connection. There are no channel classes, so `channel:` is
refused: whoever gets the page may listen, and the action that renders it is
where to check.

`turbo_refreshes_with method: :morph, scroll: :preserve`,
`turbo_exempts_page_from_cache`, `turbo_exempts_page_from_preview` and
`turbo_page_requires_reload` add their `<meta>` to the layout's
`<%= yield :head %>`; with `_tag` (`turbo_refresh_method_tag`,
`turbo_refresh_scroll_tag`) they return it.

CyberTrain's [realtime guide](https://github.com/saeki-mototsune/CyberTrain/blob/main/docs/guide/realtime.md)
has the rest: the other broadcasts, templates, WebSocket, signed stream names
and the `stream_*` settings.

| `require` | |
| --- | --- |
| `cybertrain/streams` | `Cybertrain::Stream` and its broadcasts, the endpoint, `turbo_stream_from`, `turbo_stream`, `signed_stream_name`, `stream_source_path`, `turbo_stream_action_tag`, `turbo_refreshes_with` and the other page settings |
| `cybertrain/test_help/streams` | `assert_broadcasts`, `assert_no_broadcasts`, `assert_turbo_stream` (`gen/tests.rb` requires it when `bin/NAME.rb` has the line above) |

An application that only uses `turbo_frame_tag`, `format.turbo_stream` or
`dom_id` needs no package: they are the framework's.

## Development

```sh
spin test                         # script/generator-test and script/test: what `spin publish` asks for
script/test                       # every test, compiled: some minutes each
script/test stream mysql/stream   # these ones
script/test --cruby               # the same under Ruby, in seconds: no proof that they compile
script/generator-test             # what the generator writes, and that CyberTrain's lists of this package's names are right; needs no Spinel
```

`script/turbo-rails-snapshot` renders `test/fixtures/turbo_rails.templates`
with the turbo-rails gem; `test/framework/turbo_rails.rb` compares its output
with this package's.

They use a checkout of CyberTrain in `../CyberTrain`, or in `CYBERTRAIN_ROOT`,
and `script/test` needs the Spinel release that checkout pins on `PATH`.

`spin test`, which `spin publish` runs first, is the program `test/package.rb`:
it runs `script/generator-test` and `script/test`, compiled, and shows their
output only when they fail. The tests in `test/framework` need the framework,
which this package does not depend on, so `script/test` runs them in a package
that depends on both.

The tests in `test/mysql` need a MySQL server; `script/test` leaves them out,
and says so, without one:

```sh
export "$(../CyberTrain/script/mysql-dev)"
script/test test/mysql/*.rb
```

## License

MIT, see [LICENSE](LICENSE).
