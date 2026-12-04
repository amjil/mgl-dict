defmodule MdictionaryWeb.Plugs.CorsAndRateLimitTest do
  use MdictionaryWeb.ConnCase, async: false

  alias Mdictionary.RateLimiter
  alias MdictionaryWeb.Plugs.Cors

  setup do
    prev_origins = Application.get_env(:mdictionary, :cors_allowed_origins)
    prev_rl_enabled = Application.get_env(:mdictionary, :rate_limit_enabled)
    prev_rl_cfg = Application.get_env(:mdictionary, :lookup_rate_limit)
    prev_proxy = Application.get_env(:mdictionary, :trust_proxy_headers)

    RateLimiter.reset!()

    on_exit(fn ->
      RateLimiter.reset!()
      restore_env(:cors_allowed_origins, prev_origins)
      restore_env(:rate_limit_enabled, prev_rl_enabled)
      restore_env(:lookup_rate_limit, prev_rl_cfg)
      restore_env(:trust_proxy_headers, prev_proxy)
    end)

    :ok
  end

  describe "CORS allow-list" do
    test "allows configured origins on GET/POST and OPTIONS preflight" do
      Application.put_env(:mdictionary, :cors_allowed_origins, ["https://nomio.amjil.net"])

      preflight =
        build_conn()
        |> put_req_header("origin", "https://nomio.amjil.net")
        |> options(~p"/api/v1/lookup")

      assert preflight.status == 204

      assert get_resp_header(preflight, "access-control-allow-origin") == [
               "https://nomio.amjil.net"
             ]

      assert get_resp_header(preflight, "access-control-allow-credentials") == []
      assert Enum.any?(get_resp_header(preflight, "vary"), &(&1 =~ "Origin"))

      resp =
        build_conn()
        |> put_req_header("origin", "https://nomio.amjil.net")
        |> get(~p"/api/v1/lookup", q: "ᠨᠣᠮ")

      assert resp.status == 200
      assert get_resp_header(resp, "access-control-allow-origin") == ["https://nomio.amjil.net"]
    end

    test "blocks unlisted origins on preflight and omits CORS headers on normal requests" do
      Application.put_env(:mdictionary, :cors_allowed_origins, ["https://nomio.amjil.net"])

      preflight =
        build_conn()
        |> put_req_header("origin", "https://evil.example")
        |> options(~p"/api/v1/lookup")

      assert preflight.status == 403
      assert get_resp_header(preflight, "access-control-allow-origin") == []

      resp =
        build_conn()
        |> put_req_header("origin", "https://evil.example")
        |> get(~p"/api/v1/lookup", q: "ᠨᠣᠮ")

      assert resp.status == 200
      assert get_resp_header(resp, "access-control-allow-origin") == []
    end

    test "parse_origins/1 strips wildcards and malformed entries" do
      assert Cors.parse_origins(
               "*, https://nomio.amjil.net/ , javascript:alert(1), https://xamt.amjil.net"
             ) ==
               ["https://nomio.amjil.net", "https://xamt.amjil.net"]
    end
  end

  describe "ETS rate limiting" do
    test "enforces per-IP quota, returns 429 with Retry-After, and ignores spoofed X-Forwarded-For by default" do
      Application.put_env(:mdictionary, :rate_limit_enabled, true)
      Application.put_env(:mdictionary, :lookup_rate_limit, limit: 2, window_ms: 60_000)
      Application.put_env(:mdictionary, :trust_proxy_headers, false)

      r1 = get(build_conn(), ~p"/api/v1/lookup", q: "ᠨᠣᠮ")
      assert r1.status == 200
      assert get_resp_header(r1, "x-ratelimit-limit") == ["2"]
      assert get_resp_header(r1, "x-ratelimit-remaining") == ["1"]

      # Spoofing X-Forwarded-For must NOT bypass remote_ip bucket when trust_proxy_headers is false
      r2 =
        build_conn()
        |> put_req_header("x-forwarded-for", "203.0.113.10")
        |> get(~p"/api/v1/lookup", q: "ᠨᠣᠮ")

      assert r2.status == 200
      assert get_resp_header(r2, "x-ratelimit-remaining") == ["0"]

      r3 =
        build_conn()
        |> put_req_header("x-forwarded-for", "203.0.113.99")
        |> get(~p"/api/v1/lookup", q: "ᠨᠣᠮ")

      assert %{"error" => %{"code" => "rate_limited"}} = json_response(r3, 429)
      assert get_resp_header(r3, "retry-after") != []
    end

    test "does not rate-limit OPTIONS preflight requests" do
      Application.put_env(:mdictionary, :rate_limit_enabled, true)
      Application.put_env(:mdictionary, :lookup_rate_limit, limit: 1, window_ms: 60_000)
      Application.put_env(:mdictionary, :cors_allowed_origins, ["https://nomio.amjil.net"])

      for _ <- 1..3 do
        resp =
          build_conn()
          |> put_req_header("origin", "https://nomio.amjil.net")
          |> options(~p"/api/v1/lookup")

        assert resp.status == 204
      end
    end
  end

  defp restore_env(key, nil), do: Application.delete_env(:mdictionary, key)
  defp restore_env(key, value), do: Application.put_env(:mdictionary, key, value)
end
