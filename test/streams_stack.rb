require "stringio"
require "cybertrain"
require "cybertrain/streams"
require "cybertrain/test"
require "cybertrain/test/client"

# Where Stream::Endpoint stands in the whole framework's stack, in each
# shape Application#build_stack gives it, and that booting an application
# in-process starts no poller. From CyberTrain's test/application.rb,
# test/force_ssl.rb, test/csp.rb, test/multipart_app.rb, test/health.rb,
# test/features_jobs.rb and test/boot_stages.rb, whose own stacks have no
# endpoint. SQLite through FFI: the snapshot comes from the compiled binary.

Cybertrain.logger = Cybertrain::Logger.new(StringIO.new)
ENV.delete("CYBERTRAIN_HOSTS")

def stack_config
  c = Cybertrain::Config.new
  c.env = "test"
  c.database_path = ":memory:"
  c.log_level = :none
  c.secret_key_base = "streams-stack-secret"
  c
end

def stack_app(config)
  Cybertrain::Application.new(router: Cybertrain::Router.new, url_resolver: ->(name, args, options) { "/" }, config: config)
end

# The stack's class names, outermost first, without the namespace.
def stack_of(config)
  names = Array.new(0) { "" }
  node = stack_app(config).stack
  until node.nil?
    names << node.class.name.delete_prefix("Cybertrain::")
    node = node.app
  end
  names.join(" ")
end

test "the streams come between the feeds and the cache under require \"cybertrain\"" do
  assert_equal "jobs,feeds,streams,cache,rate_limit,agent", Cybertrain::Features.feature_names.join(",")
end

test "the whole stack: inside RequestLogger, outside HealthCheck" do
  c = stack_config
  c.log_level = :info
  assert_equal "RequestId RequestLogger Stream::Endpoint HealthCheck Static MethodOverride SessionStore CsrfProtection Router", stack_of(c)
end

test "without the health check, and without the request log, the static files and the CSRF check" do
  c = stack_config
  c.log_level = :info
  c.health_path = ""
  assert_equal "RequestId RequestLogger Stream::Endpoint Static MethodOverride SessionStore CsrfProtection Router", stack_of(c)
  c = stack_config
  c.env = "development"
  c.static_files = false
  c.csrf = false
  assert_equal "RequestId HostAuthorization Stream::Endpoint HealthCheck MethodOverride SessionStore Router", stack_of(c)
end

test "in production, inside ErrorPages" do
  c = stack_config
  c.env = "production"
  c.static_files = false
  c.csrf = false
  assert_equal "RequestId ErrorPages Stream::Endpoint HealthCheck MethodOverride SessionStore Router", stack_of(c)
  c.csrf = true
  assert_equal "RequestId ErrorPages Stream::Endpoint HealthCheck MethodOverride SessionStore CsrfProtection Router", stack_of(c)
end

test "inside the host check and the HTTPS redirect" do
  c = stack_config
  assert_equal "RequestId Stream::Endpoint HealthCheck Static MethodOverride SessionStore CsrfProtection Router", stack_of(c)
  c.force_ssl = true
  assert_equal "RequestId SslRedirect Stream::Endpoint HealthCheck Static MethodOverride SessionStore CsrfProtection Router", stack_of(c)
  # CYBERTRAIN_HOSTS is read when the Config is made.
  ENV["CYBERTRAIN_HOSTS"] = "app.example"
  c = stack_config
  ENV.delete("CYBERTRAIN_HOSTS")
  c.force_ssl = true
  assert_equal "RequestId HostAuthorization SslRedirect Stream::Endpoint HealthCheck Static MethodOverride SessionStore CsrfProtection Router",
               stack_of(c)
end

test "booting and serving a request in-process starts no poller" do
  app = stack_app(stack_config)
  app.boot
  ctx = Cybertrain::Context.new(Cybertrain::Request.new("GET", "/nothing", { "host" => "localhost" }, ""))
  app.call(ctx)
  assert_equal 404, ctx.response.status
  refute Cybertrain::Stream::Poller.running?
  app.shutdown
end

test "inside the policy header" do
  c = stack_config
  c.content_security_policy do |p|
    p.default_src :self
  end
  assert_equal "RequestId ContentSecurityPolicyHeader Stream::Endpoint HealthCheck Static MethodOverride SessionStore CsrfProtection Router",
               stack_of(c)
end

Cybertrain::Test.run!
