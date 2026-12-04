defmodule Mdictionary.MglId.Client do
  @moduledoc "OIDC Authorization Code + PKCE client for Mgl ID."

  alias Mdictionary.MglId
  alias Mdictionary.MglId.{Discovery, Pkce}

  @doc """
  Builds the authorization URL. Returns `{:ok, url, txn}`; `txn` must be kept
  server-side (session) until the callback.
  """
  def authorize_url(opts \\ []) do
    redirect_uri = Keyword.get(opts, :redirect_uri, MglId.redirect_uri())
    return_to = Keyword.get(opts, :return_to, "/")

    state = random_token()
    nonce = random_token()
    verifier = Pkce.verifier()

    with {:ok, endpoint} <- Discovery.authorization_endpoint() do
      query =
        URI.encode_query(%{
          "response_type" => "code",
          "client_id" => MglId.client_id(),
          "redirect_uri" => redirect_uri,
          "scope" => Enum.join(MglId.scopes(), " "),
          "state" => state,
          "nonce" => nonce,
          "code_challenge" => Pkce.challenge(verifier),
          "code_challenge_method" => Pkce.challenge_method()
        })

      txn = %{
        "state" => state,
        "nonce" => nonce,
        "code_verifier" => verifier,
        "redirect_uri" => redirect_uri,
        "return_to" => return_to,
        "expires_at" =>
          DateTime.utc_now()
          |> DateTime.add(MglId.transaction_ttl_seconds(), :second)
          |> DateTime.to_iso8601()
      }

      sep = if String.contains?(endpoint, "?"), do: "&", else: "?"
      {:ok, endpoint <> sep <> query, txn}
    end
  end

  @doc "Exchanges an authorization code for tokens. Returns the decoded JSON body."
  def exchange_code(code, txn) when is_binary(code) and is_map(txn) do
    with {:ok, endpoint} <- Discovery.token_endpoint() do
      body = %{
        "grant_type" => "authorization_code",
        "code" => code,
        "redirect_uri" => txn["redirect_uri"],
        "client_id" => MglId.client_id(),
        "client_secret" => MglId.client_secret(),
        "code_verifier" => txn["code_verifier"]
      }

      opts =
        Keyword.merge(
          [form: body, headers: [{"accept", "application/json"}]],
          MglId.req_options()
        )

      case Req.post(endpoint, opts) do
        {:ok, %{status: 200, body: response}} when is_map(response) -> {:ok, response}
        {:ok, %{status: status, body: body}} -> {:error, {:token_endpoint, status, body}}
        {:error, reason} -> {:error, reason}
      end
    end
  end

  defp random_token, do: :crypto.strong_rand_bytes(32) |> Base.url_encode64(padding: false)
end
