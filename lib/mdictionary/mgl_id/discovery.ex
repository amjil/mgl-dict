defmodule Mdictionary.MglId.Discovery do
  @moduledoc "OpenID Connect Discovery for Mgl ID."

  alias Mdictionary.MglId
  alias Mdictionary.MglId.Cache

  @cache_ttl_ms :timer.hours(1)
  @required_keys ~w(issuer authorization_endpoint token_endpoint jwks_uri)

  def fetch(opts \\ []) do
    key = {:discovery, MglId.issuer()}

    if Keyword.get(opts, :force, false) do
      refresh(key)
    else
      case Cache.get(key) do
        {:ok, doc} -> {:ok, doc}
        :miss -> refresh(key)
      end
    end
  end

  def authorization_endpoint(opts \\ []),
    do: with({:ok, doc} <- fetch(opts), do: {:ok, doc["authorization_endpoint"]})

  def token_endpoint(opts \\ []),
    do: with({:ok, doc} <- fetch(opts), do: {:ok, doc["token_endpoint"]})

  def jwks_uri(opts \\ []), do: with({:ok, doc} <- fetch(opts), do: {:ok, doc["jwks_uri"]})

  defp refresh(key) do
    issuer = MglId.issuer()
    url = issuer <> "/.well-known/openid-configuration"

    case Req.get(url, Keyword.merge([decode_body: true], MglId.req_options())) do
      {:ok, %{status: 200, body: body}} when is_map(body) ->
        case validate(body, issuer) do
          :ok ->
            :ok = Cache.put(key, body, @cache_ttl_ms)
            {:ok, body}

          {:error, _} = error ->
            error
        end

      {:ok, %{status: status}} ->
        {:error, {:http_status, status}}

      {:error, reason} ->
        {:error, reason}
    end
  end

  defp validate(doc, expected_issuer) do
    missing = Enum.reject(@required_keys, &Map.has_key?(doc, &1))

    cond do
      missing != [] ->
        {:error, {:missing_keys, missing}}

      String.trim_trailing(doc["issuer"], "/") != expected_issuer ->
        {:error, {:issuer_mismatch, doc["issuer"]}}

      true ->
        :ok
    end
  end
end
