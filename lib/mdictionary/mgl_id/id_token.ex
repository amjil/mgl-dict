defmodule Mdictionary.MglId.IdToken do
  @moduledoc "ID Token validation (RS256 + JWKS) for Mgl ID."

  alias Mdictionary.MglId
  alias Mdictionary.MglId.{Cache, Discovery}

  @jwks_ttl_ms :timer.hours(1)
  @allowed_algs ["RS256"]
  @clock_skew_seconds 60

  @doc """
  Verifies the JWT signature and required claims.

  Options:
    * `:nonce` - required expected nonce
  """
  def verify(id_token, opts \\ []) when is_binary(id_token) do
    expected_nonce = Keyword.fetch!(opts, :nonce)

    with {:ok, header} <- peek_header(id_token),
         :ok <- validate_alg(header) do
      case verify_with_jwks(id_token, header, expected_nonce, false) do
        {:error, :unknown_kid} ->
          # One refresh retry for key rotation.
          verify_with_jwks(id_token, header, expected_nonce, true)

        other ->
          other
      end
    end
  end

  defp verify_with_jwks(id_token, header, expected_nonce, force?) do
    with {:ok, jwk} <- resolve_jwk(header, force?),
         {:ok, claims} <- verify_signature(id_token, jwk),
         :ok <- validate_claims(claims, expected_nonce) do
      {:ok, claims}
    end
  end

  defp peek_header(id_token) do
    with [header_b64, _payload, _sig] <- String.split(id_token, "."),
         {:ok, json} <- Base.url_decode64(header_b64, padding: false),
         {:ok, %{} = header} <- Jason.decode(json) do
      {:ok, header}
    else
      _ -> {:error, :invalid_jwt}
    end
  end

  defp validate_alg(%{"alg" => alg}) when alg in @allowed_algs, do: :ok
  defp validate_alg(%{"alg" => "none"}), do: {:error, :alg_none}
  defp validate_alg(%{"alg" => _}), do: {:error, :unsupported_alg}
  defp validate_alg(_), do: {:error, :missing_alg}

  defp resolve_jwk(header, force?) do
    with {:ok, jwks} <- fetch_jwks(force?),
         {:ok, jwk_map} <- find_key(jwks, Map.get(header, "kid")) do
      {:ok, JOSE.JWK.from_map(jwk_map)}
    end
  end

  defp jwks_cache_key, do: {:jwks, MglId.issuer()}

  defp fetch_jwks(false) do
    case Cache.get(jwks_cache_key()) do
      {:ok, jwks} -> {:ok, jwks}
      :miss -> fetch_jwks(true)
    end
  end

  defp fetch_jwks(true) do
    with {:ok, uri} <- Discovery.jwks_uri(),
         {:ok, %{status: 200, body: %{"keys" => keys} = body}} when is_list(keys) <-
           Req.get(uri, Keyword.merge([decode_body: true], MglId.req_options())) do
      :ok = Cache.put(jwks_cache_key(), body, @jwks_ttl_ms)
      {:ok, body}
    else
      {:ok, %{status: 200}} -> {:error, :jwks_missing_keys}
      {:ok, %{status: status}} -> {:error, {:jwks_http_status, status}}
      {:error, reason} -> {:error, reason}
      other -> {:error, {:jwks_unexpected, other}}
    end
  end

  defp find_key(%{"keys" => keys}, kid) when is_list(keys) do
    key =
      cond do
        is_binary(kid) and kid != "" -> Enum.find(keys, &(Map.get(&1, "kid") == kid))
        length(keys) == 1 -> List.first(keys)
        true -> nil
      end

    if is_map(key), do: {:ok, key}, else: {:error, :unknown_kid}
  end

  defp find_key(_, _), do: {:error, :jwks_missing_keys}

  defp verify_signature(id_token, jwk) do
    case JOSE.JWT.verify_strict(jwk, @allowed_algs, id_token) do
      {true, %JOSE.JWT{fields: claims}, _jws} -> {:ok, claims}
      {false, _, _} -> {:error, :invalid_signature}
      other -> {:error, {:verify_failed, other}}
    end
  rescue
    _ -> {:error, :invalid_signature}
  end

  defp validate_claims(claims, expected_nonce) do
    now = System.system_time(:second)

    with :ok <- validate_iss(claims),
         :ok <- validate_aud(claims, MglId.client_id()),
         :ok <- require_sub(claims),
         :ok <- validate_exp(claims, now),
         :ok <- validate_iat(claims, now),
         :ok <- validate_nbf(claims, now) do
      validate_nonce(claims, expected_nonce)
    end
  end

  defp validate_iss(%{"iss" => iss}) when is_binary(iss) do
    if String.trim_trailing(iss, "/") == MglId.issuer(),
      do: :ok,
      else: {:error, {:claim_mismatch, "iss"}}
  end

  defp validate_iss(_), do: {:error, {:missing_claim, "iss"}}

  defp validate_nonce(%{"nonce" => nonce}, expected)
       when is_binary(nonce) and is_binary(expected) do
    if Plug.Crypto.secure_compare(nonce, expected),
      do: :ok,
      else: {:error, {:claim_mismatch, "nonce"}}
  end

  defp validate_nonce(_, _), do: {:error, {:claim_mismatch, "nonce"}}

  defp validate_aud(claims, client_id) do
    case Map.get(claims, "aud") do
      ^client_id ->
        :ok

      [^client_id] ->
        :ok

      list when is_list(list) ->
        cond do
          client_id not in list -> {:error, {:claim_mismatch, "aud"}}
          Map.get(claims, "azp") == client_id -> :ok
          true -> {:error, {:claim_mismatch, "azp"}}
        end

      _ ->
        {:error, {:claim_mismatch, "aud"}}
    end
  end

  defp require_sub(%{"sub" => sub}) when is_binary(sub) and sub != "", do: :ok
  defp require_sub(_), do: {:error, {:missing_claim, "sub"}}

  defp validate_exp(%{"exp" => exp}, now) when is_integer(exp) do
    if now <= exp + @clock_skew_seconds, do: :ok, else: {:error, :token_expired}
  end

  defp validate_exp(_, _), do: {:error, {:missing_claim, "exp"}}

  defp validate_iat(%{"iat" => iat}, now) when is_integer(iat) do
    if iat <= now + @clock_skew_seconds, do: :ok, else: {:error, :iat_in_future}
  end

  defp validate_iat(_, _), do: {:error, {:missing_claim, "iat"}}

  defp validate_nbf(%{"nbf" => nbf}, now) when is_integer(nbf) do
    if now + @clock_skew_seconds >= nbf, do: :ok, else: {:error, :token_not_yet_valid}
  end

  defp validate_nbf(_, _), do: :ok
end
