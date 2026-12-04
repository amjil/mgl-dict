defmodule Mdictionary.MglIdStub do
  @moduledoc """
  Test double for mgl-id: serves discovery, JWKS and the token endpoint through
  `Req.Test` and signs ID tokens with a throwaway RSA key.
  """

  import ExUnit.Assertions
  import Phoenix.ConnTest

  @issuer "http://mgl-id.test"
  @kid "test-key"
  @client_id "mdictionary-test-client"
  @endpoint MdictionaryWeb.Endpoint

  def issuer, do: @issuer
  def client_id, do: @client_id

  def jwk do
    case :persistent_term.get({__MODULE__, :jwk}, nil) do
      nil ->
        jwk = JOSE.JWK.generate_key({:rsa, 2048})
        :persistent_term.put({__MODULE__, :jwk}, jwk)
        jwk

      jwk ->
        jwk
    end
  end

  def public_jwks do
    {_, map} = jwk() |> JOSE.JWK.to_public() |> JOSE.JWK.to_map()
    %{"keys" => [Map.merge(map, %{"kid" => @kid, "alg" => "RS256", "use" => "sig"})]}
  end

  @doc "Signs claims as an RS256 ID token. Options: `:jwk`, `:alg_header`."
  def sign(claims, opts \\ []) do
    key = Keyword.get(opts, :jwk, jwk())
    header = %{"alg" => "RS256", "typ" => "JWT", "kid" => @kid}
    {_, token} = key |> JOSE.JWT.sign(header, claims) |> JOSE.JWS.compact()
    token
  end

  def base_claims(overrides \\ %{}) do
    now = System.system_time(:second)

    Map.merge(
      %{
        "iss" => @issuer,
        "aud" => @client_id,
        "sub" => Ecto.UUID.generate(),
        "iat" => now,
        "exp" => now + 600,
        "preferred_username" => "mglperson#{System.unique_integer([:positive])}",
        "name" => "Mgl Person"
      },
      overrides
    )
  end

  @doc """
  Installs the stub for the current test process. `claims_fun` receives the
  token request params and returns the ID token claims (or `{:error, status}`).
  """
  def install(claims_fun \\ fn _params -> {:error, 400} end) do
    Req.Test.stub(Mdictionary.MglId, fn conn ->
      case {conn.method, conn.request_path} do
        {"GET", "/.well-known/openid-configuration"} ->
          Req.Test.json(conn, %{
            "issuer" => @issuer,
            "authorization_endpoint" => @issuer <> "/oauth/authorize",
            "token_endpoint" => @issuer <> "/oauth/token",
            "jwks_uri" => @issuer <> "/.well-known/jwks.json"
          })

        {"GET", "/.well-known/jwks.json"} ->
          Req.Test.json(conn, public_jwks())

        {"POST", "/oauth/token"} ->
          {:ok, body, conn} = Plug.Conn.read_body(conn)
          params = URI.decode_query(body)

          case claims_fun.(params) do
            {:error, status} ->
              conn |> Plug.Conn.put_status(status) |> Req.Test.json(%{"error" => "invalid_grant"})

            claims when is_map(claims) ->
              Req.Test.json(conn, %{
                "access_token" => "at",
                "token_type" => "Bearer",
                "id_token" => sign(claims)
              })
          end

        _ ->
          Plug.Conn.send_resp(conn, 404, "not found")
      end
    end)
  end

  @doc """
  Runs the browser side of the flow: GET /auth/mgl, then the callback with the
  claims the stub should return. Returns `{start_conn, callback_conn}`.
  """
  def sign_in(conn, claim_overrides, opts \\ []) do
    return_to = Keyword.get(opts, :return_to)
    suffix = if return_to, do: "?return_to=#{URI.encode_www_form(return_to)}", else: ""

    # Discovery is fetched while starting the flow.
    install()

    start_conn =
      Phoenix.ConnTest.get(conn, "/auth/mgl" <> suffix)

    location = redirected_to(start_conn, 302)
    assert String.starts_with?(location, @issuer <> "/oauth/authorize?")

    query = location |> URI.parse() |> Map.fetch!(:query) |> URI.decode_query()
    assert query["code_challenge_method"] == "S256"
    assert query["client_id"] == @client_id

    install(fn params ->
      assert params["code_verifier"] != nil
      assert params["client_secret"] == "mdictionary-test-secret"
      base_claims(Map.put(claim_overrides, "nonce", Keyword.get(opts, :nonce, query["nonce"])))
    end)

    state = Keyword.get(opts, :state, query["state"])

    callback_conn =
      start_conn
      |> Phoenix.ConnTest.recycle()
      |> Phoenix.ConnTest.get("/oauth/callback?code=abc&state=#{URI.encode_www_form(state)}")

    {start_conn, callback_conn}
  end
end
