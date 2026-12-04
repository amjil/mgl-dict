import Config

# Configure your database
#
# The MIX_TEST_PARTITION environment variable can be used
# to provide built-in test partitioning in CI environment.
# Run `mix help test` for more information.
config :mdictionary, Mdictionary.Repo,
  username: System.get_env("PGUSER", "amjil"),
  password: System.get_env("PGPASSWORD", ""),
  hostname: System.get_env("PGHOST", "localhost"),
  database: "mdictionary_test#{System.get_env("MIX_TEST_PARTITION")}",
  pool: Ecto.Adapters.SQL.Sandbox,
  pool_size: System.schedulers_online() * 2

# We don't run a server during test. If one is required,
# you can enable the server option below.
config :mdictionary, MdictionaryWeb.Endpoint,
  http: [ip: {127, 0, 0, 1}, port: 4002],
  secret_key_base: "+s9eQo5sXQL4tJycbup8GlyB0G+ml5SMqv0cs4jr8V6je/dgfgbLsFMrDpSBIh5V",
  server: false

# Disable Oban plugins/queues in test; insert jobs manually when needed
config :mdictionary, Oban, testing: :manual

# Isolate uploaded import files during test runs
config :mdictionary, :import_upload_dir, Path.expand("../tmp/test_import_uploads", __DIR__)

# Print only warnings and errors during test
config :logger, level: :warning

# Initialize plugs at runtime for faster test compilation
config :phoenix, :plug_init_mode, :runtime

# Enable helpful, but potentially expensive runtime checks
config :phoenix_live_view,
  enable_expensive_runtime_checks: true

# Sort query params output of verified routes for robust url comparisons
config :phoenix,
  sort_verified_routes_query_params: true

# Test: allow header-based identity and the open-admin bypass.
config :mdictionary,
  open_admin: true,
  trust_header_auth: true,
  ime_base_url: ""

# Mgl ID is stubbed through Req.Test (see test/support/mgl_id_stub.ex).
config :mdictionary, Mdictionary.MglId,
  enabled: true,
  issuer: "http://mgl-id.test",
  client_id: "mdictionary-test-client",
  client_secret: "mdictionary-test-secret",
  redirect_uri: "http://localhost:4002/oauth/callback",
  req_options: [plug: {Req.Test, Mdictionary.MglId}, retry: false]

# Disable rate limiting by default so concurrent tests don't interfere.
config :mdictionary,
  rate_limit_enabled: false,
  cors_allowed_origins: ["https://nomio.amjil.net", "https://xamt.amjil.net"]
