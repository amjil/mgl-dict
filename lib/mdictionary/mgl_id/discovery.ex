defmodule Mdictionary.MglId.Discovery do
  @moduledoc "OpenID Connect Discovery for Mgl ID."

  alias Mdictionary.MglId
  alias Mdictionary.MglId.Cache

  @cache_ttl_ms :timer.hours(1)
  @required_keys ~w(issuer authorization_endpoint token_endpoint jwks_uri)
  @endpoint_keys ~w(authorization_endpoint token_endpoint jwks_uri)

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
    require_https? = MglId.require_https?()

    with {:ok, _origin} <- parse_origin(issuer, require_https?) do
      url = issuer <> "/.well-known/openid-configuration"

      case Req.get(url, Keyword.merge([decode_body: true], MglId.req_options())) do
        {:ok, %{status: 200, body: body}} when is_map(body) ->
          case validate(body, issuer, require_https?) do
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
    else
      {:error, :https_required} -> {:error, {:https_required, "issuer", issuer}}
      :error -> {:error, {:invalid_issuer_url, issuer}}
    end
  end

  defp validate(doc, expected_issuer, require_https?) do
    missing = Enum.reject(@required_keys, &Map.has_key?(doc, &1))

    cond do
      missing != [] ->
        {:error, {:missing_keys, missing}}

      not is_binary(doc["issuer"]) or
          String.trim_trailing(doc["issuer"], "/") != expected_issuer ->
        {:error, {:issuer_mismatch, doc["issuer"]}}

      true ->
        validate_endpoints(doc, expected_issuer, require_https?)
    end
  end

  # Endpoints must share the configured issuer's origin (scheme, host, port) and
  # satisfy the HTTPS policy, so a tampered document cannot redirect elsewhere.
  defp validate_endpoints(doc, expected_issuer, require_https?) do
    with {:ok, expected_origin} <- parse_origin(expected_issuer, require_https?) do
      Enum.reduce_while(@endpoint_keys, :ok, fn key, :ok ->
        url = Map.get(doc, key)

        case parse_origin(url, require_https?) do
          {:ok, ^expected_origin} ->
            {:cont, :ok}

          {:error, :https_required} ->
            {:halt, {:error, {:https_required, key, url}}}

          _ ->
            {:halt, {:error, {:untrusted_endpoint, key, url}}}
        end
      end)
    else
      {:error, :https_required} -> {:error, {:https_required, "issuer", expected_issuer}}
      :error -> {:error, {:invalid_issuer_url, expected_issuer}}
    end
  end

  defp parse_origin(url, require_https?) when is_binary(url) do
    case URI.parse(String.trim(url)) do
      %URI{scheme: scheme, host: host, port: port}
      when is_binary(scheme) and is_binary(host) and host != "" ->
        down_scheme = String.downcase(scheme)

        cond do
          down_scheme == "https" ->
            {:ok, {"https", String.downcase(host), port}}

          down_scheme == "http" and not require_https? ->
            {:ok, {"http", String.downcase(host), port}}

          down_scheme == "http" and require_https? ->
            {:error, :https_required}

          true ->
            :error
        end

      _ ->
        :error
    end
  end

  defp parse_origin(_, _), do: :error
end
