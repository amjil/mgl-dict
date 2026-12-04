import Config

# config/runtime.exs is executed for all environments, including
# during releases. It is executed after compilation and before the
# system starts, so it is typically used to load production configuration
# and secrets from environment variables or elsewhere. Do not define
# any compile-time configuration in here, as it won't be applied.
# The block below contains prod specific runtime configuration.

# ## Using releases
#
# If you use `mix release`, you need to explicitly enable the server
# by passing the PHX_SERVER=true when you start it:
#
#     PHX_SERVER=true bin/mdictionary start
#
# Alternatively, you can use `mix phx.gen.release` to generate a `bin/server`
# script that automatically sets the env var above.
if System.get_env("PHX_SERVER") do
  config :mdictionary, MdictionaryWeb.Endpoint, server: true
end

config :mdictionary, MdictionaryWeb.Endpoint,
  http: [port: String.to_integer(System.get_env("PORT", "4002"))]

if import_upload_dir = System.get_env("IMPORT_UPLOAD_DIR") do
  config :mdictionary, :import_upload_dir, import_upload_dir
end

if cors_raw = System.get_env("CORS_ALLOWED_ORIGINS") do
  config :mdictionary,
         :cors_allowed_origins,
         MdictionaryWeb.Plugs.Cors.parse_origins(cors_raw)
end

if rpm_raw = System.get_env("LOOKUP_RATE_LIMIT_PER_MIN") do
  case Integer.parse(rpm_raw) do
    {n, ""} when n > 0 ->
      config :mdictionary, :lookup_rate_limit, limit: n, window_ms: 60_000

    _ ->
      :ok
  end
end

if System.get_env("TRUST_PROXY_HEADERS") in ~w(true 1) do
  config :mdictionary, :trust_proxy_headers, true
end

if ime_base_url = System.get_env("MGL_IME_BASE_URL") do
  config :mdictionary, :ime_base_url, ime_base_url
end

# Mgl ID OIDC. Only override defaults when explicitly configured so
# dev/test config keeps working without MGL_ID_* variables.
if System.get_env("MGL_ID_ENABLED") || System.get_env("MGL_ID_CLIENT_ID") do
  mgl_enabled? = System.get_env("MGL_ID_ENABLED", "false") in ~w(true 1)
  mgl_client_id = System.get_env("MGL_ID_CLIENT_ID")
  mgl_client_secret = System.get_env("MGL_ID_CLIENT_SECRET")

  if mgl_enabled? and mgl_client_id in [nil, ""] do
    raise "MGL_ID_ENABLED is true but MGL_ID_CLIENT_ID is missing"
  end

  if mgl_enabled? and mgl_client_secret in [nil, ""] do
    raise "MGL_ID_ENABLED is true but MGL_ID_CLIENT_SECRET is missing"
  end

  mgl_opts =
    [
      enabled: mgl_enabled?,
      issuer: System.get_env("MGL_ID_ISSUER"),
      client_id: mgl_client_id,
      client_secret: mgl_client_secret,
      redirect_uri: System.get_env("MGL_ID_REDIRECT_URI"),
      scopes: System.get_env("MGL_ID_SCOPES")
    ]
    |> Enum.reject(fn {_k, v} -> is_nil(v) end)

  config :mdictionary, Mdictionary.MglId, mgl_opts
end

# "sub:role,sub:role" with role = manage | review.
if admins = System.get_env("MGL_ID_ADMINS") do
  config :mdictionary, :mgl_id_admins, Mdictionary.Accounts.AdminGrants.parse(admins)
end

if config_env() == :prod do
  # OIDC issuer/discovery endpoints must use HTTPS in production. Private-network
  # deployments (e.g. Headscale) may opt out explicitly with MGL_ID_ALLOW_INSECURE_HTTP=true.
  allow_insecure_oidc_http? =
    System.get_env("MGL_ID_ALLOW_INSECURE_HTTP", "false") in ~w(true 1)

  config :mdictionary, Mdictionary.MglId, require_https: not allow_insecure_oidc_http?

  database_url =
    System.get_env("DATABASE_URL") ||
      raise """
      environment variable DATABASE_URL is missing.
      For example: ecto://USER:PASS@HOST/DATABASE
      """

  maybe_ipv6 = if System.get_env("ECTO_IPV6") in ~w(true 1), do: [:inet6], else: []

  config :mdictionary, Mdictionary.Repo,
    # ssl: true,
    url: database_url,
    pool_size: String.to_integer(System.get_env("POOL_SIZE") || "10"),
    # For machines with several cores, consider starting multiple pools of `pool_size`
    # pool_count: 4,
    socket_options: maybe_ipv6

  # The secret key base is used to sign/encrypt cookies and other secrets.
  # A default value is used in config/dev.exs and config/test.exs but you
  # want to use a different value for prod and you most likely don't want
  # to check this value into version control, so we use an environment
  # variable instead.
  secret_key_base =
    System.get_env("SECRET_KEY_BASE") ||
      raise """
      environment variable SECRET_KEY_BASE is missing.
      You can generate one by calling: mix phx.gen.secret
      """

  ime_base_url =
    case System.get_env("MGL_IME_BASE_URL") do
      url when is_binary(url) and url != "" ->
        String.trim(url)

      _ ->
        raise """
        environment variable MGL_IME_BASE_URL is missing.
        For example: https://ime.example.com
        """
    end

  config :mdictionary, :ime_base_url, ime_base_url

  host = System.get_env("PHX_HOST") || "example.com"

  config :mdictionary, :dns_cluster_query, System.get_env("DNS_CLUSTER_QUERY")

  config :mdictionary, MdictionaryWeb.Endpoint,
    url: [host: host, port: 443, scheme: "https"],
    http: [
      # Enable IPv6 and bind on all interfaces.
      # Set it to  {0, 0, 0, 0, 0, 0, 0, 1} for local network only access.
      # See the documentation on https://hexdocs.pm/bandit/Bandit.html#t:options/0
      # for details about using IPv6 vs IPv4 and loopback vs public addresses.
      ip: {0, 0, 0, 0, 0, 0, 0, 0}
    ],
    secret_key_base: secret_key_base

  # ## SSL Support
  #
  # To get SSL working, you will need to add the `https` key
  # to your endpoint configuration:
  #
  #     config :mdictionary, MdictionaryWeb.Endpoint,
  #       https: [
  #         ...,
  #         port: 443,
  #         cipher_suite: :strong,
  #         keyfile: System.get_env("SOME_APP_SSL_KEY_PATH"),
  #         certfile: System.get_env("SOME_APP_SSL_CERT_PATH")
  #       ]
  #
  # The `cipher_suite` is set to `:strong` to support only the
  # latest and more secure SSL ciphers. This means old browsers
  # and clients may not be supported. You can set it to
  # `:compatible` for wider support.
  #
  # `:keyfile` and `:certfile` expect an absolute path to the key
  # and cert in disk or a relative path inside priv, for example
  # "priv/ssl/server.key". For all supported SSL configuration
  # options, see https://hexdocs.pm/plug/Plug.SSL.html#configure/1
  #
  # We also recommend setting `force_ssl` in your config/prod.exs,
  # ensuring no data is ever sent via http, always redirecting to https:
  #
  #     config :mdictionary, MdictionaryWeb.Endpoint,
  #       force_ssl: [hsts: true]
  #
  # Check `Plug.SSL` for all available options in `force_ssl`.
end
