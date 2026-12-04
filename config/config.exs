# This file is responsible for configuring your application
# and its dependencies with the aid of the Config module.
#
# This configuration file is loaded before any dependency and
# is restricted to this project.

# General application configuration
import Config

config :mdictionary,
  ecto_repos: [Mdictionary.Repo],
  generators: [timestamp_type: :utc_datetime, binary_id: true],
  cors_allowed_origins: [],
  rate_limit_enabled: true,
  trust_proxy_headers: false,
  lookup_rate_limit: [limit: 60, window_ms: 60_000],
  # Sibling checkouts for `mix mdictionary.vendor`
  # Override via MGL_COMMON_UI_PATH / MGL_WEB_IME_PATH
  # From config/ → ../../../.. = projects/, then js/<package>
  mgl_common_ui_path: Path.expand("../../../../js/mgl-common-ui.js", __DIR__),
  mgl_web_ime_path: Path.expand("../../../../js/mgl-web-ime.js", __DIR__)

# Mgl ID (mgl-id) OIDC login for /admin. Credentials come from MGL_ID_* in runtime.exs.
config :mdictionary, Mdictionary.MglId,
  enabled: false,
  issuer: "http://100.64.0.8:4004",
  client_id: nil,
  client_secret: nil,
  # nil = "<endpoint url>/oauth/callback"
  redirect_uri: nil,
  scopes: "openid profile email"

# Mgl ID subject => "manage" | "review". Override with MGL_ID_ADMINS="sub:role,sub:role".
config :mdictionary, :mgl_id_admins, %{}

# Unauthenticated /admin requests are sent here.
config :mdictionary, :admin_login_url, "/auth/mgl"

config :mdictionary, Oban,
  repo: Mdictionary.Repo,
  queues: [default: 10, import: 5, search: 5],
  plugins: [
    {Oban.Plugins.Pruner, max_age: 60 * 60 * 24 * 7},
    {Oban.Plugins.Cron,
     crontab: [
       {"0 3 * * *", Mdictionary.Workers.CleanupImportFiles}
     ]}
  ]

# Configure the endpoint
config :mdictionary, MdictionaryWeb.Endpoint,
  url: [host: "localhost"],
  adapter: Bandit.PhoenixAdapter,
  render_errors: [
    formats: [html: MdictionaryWeb.ErrorHTML, json: MdictionaryWeb.ErrorJSON],
    layout: false
  ],
  pubsub_server: Mdictionary.PubSub,
  live_view: [signing_salt: "CxSMZh2U"]

# Configure esbuild (the version is required)
config :esbuild,
  version: "0.25.4",
  mdictionary: [
    args:
      ~w(js/app.js --bundle --target=es2022 --outdir=../priv/static/assets/js --external:/fonts/* --external:/images/* --alias:@=. --alias:mgl-common-ui=./vendor/mgl-common-ui/index.js --alias:mgl-web-ime=./vendor/mgl-web-ime/index.js),
    cd: Path.expand("../assets", __DIR__),
    env: %{"NODE_PATH" => [Path.expand("../deps", __DIR__), Mix.Project.build_path()]}
  ]

# Configure tailwind (the version is required)
config :tailwind,
  version: "4.1.12",
  mdictionary: [
    args: ~w(
      --input=assets/css/app.css
      --output=priv/static/assets/css/app.css
    ),
    cd: Path.expand("..", __DIR__)
  ]

# Configure Elixir's Logger
config :logger, :default_formatter,
  format: "$time $metadata[$level] $message\n",
  metadata: [:request_id]

# Use Jason for JSON parsing in Phoenix
config :phoenix, :json_library, Jason

# Register .jsonl extension for LiveView allow_upload
config :mime, :types, %{
  "application/x-ndjson" => ["jsonl"]
}

# Import environment specific config. This must remain at the bottom
# of this file so it overrides the configuration defined above.
import_config "#{config_env()}.exs"
