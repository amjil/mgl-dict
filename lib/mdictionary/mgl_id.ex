defmodule Mdictionary.MglId do
  @moduledoc """
  Configuration and feature flag for Mgl ID (mgl-id) OIDC login of the admin UI.

  Configured under `config :mdictionary, Mdictionary.MglId` (see `config/config.exs`
  and the `MGL_ID_*` variables in `config/runtime.exs`).
  """

  @default_scopes "openid profile email"
  @env Mix.env()

  def enabled? do
    config()[:enabled] == true and present?(config()[:client_id]) and
      present?(config()[:client_secret])
  end

  @doc "Whether OIDC issuer and discovery endpoints must use HTTPS."
  def require_https? do
    Keyword.get(config(), :require_https, @env == :prod) == true
  end

  def config, do: Application.get_env(:mdictionary, __MODULE__, [])

  def issuer, do: config() |> Keyword.fetch!(:issuer) |> String.trim_trailing("/")

  def client_id, do: Keyword.fetch!(config(), :client_id)

  def client_secret, do: Keyword.fetch!(config(), :client_secret)

  @doc "Callback URL registered in mgl-id. Defaults to `<endpoint url>/oauth/callback`."
  def redirect_uri do
    case config()[:redirect_uri] do
      uri when is_binary(uri) and uri != "" ->
        uri

      _ ->
        MdictionaryWeb.Endpoint.url() <> "/oauth/callback"
    end
  end

  def scopes do
    config()
    |> Keyword.get(:scopes, @default_scopes)
    |> case do
      scopes when is_binary(scopes) -> String.split(scopes, ~r/\s+/, trim: true)
      scopes when is_list(scopes) -> Enum.map(scopes, &to_string/1)
    end
  end

  def transaction_ttl_seconds, do: Keyword.get(config(), :transaction_ttl_seconds, 600)

  @doc "Extra Req options (e.g. `plug: {Req.Test, Mdictionary.MglId}` in tests)."
  def req_options, do: Keyword.get(config(), :req_options, [])

  defp present?(value), do: is_binary(value) and value != ""
end
