defmodule MdictionaryWeb.Plugs.RateLimit do
  @moduledoc """
  Fixed-window rate limiting Plug backed by `Mdictionary.RateLimiter`.

  Uses `conn.remote_ip` by default; `x-forwarded-for` is consulted only when
  `:trust_proxy_headers` is explicitly enabled in application config.
  """

  @behaviour Plug

  import Plug.Conn
  import Phoenix.Controller, only: [json: 2]

  alias Mdictionary.RateLimiter

  @default_limit 60
  @default_window_ms 60_000

  @impl Plug
  def init(opts) when is_list(opts) do
    %{
      bucket: Keyword.get(opts, :bucket, "public_api"),
      config_key: Keyword.get(opts, :config_key, :lookup_rate_limit),
      limit: Keyword.get(opts, :limit),
      window_ms: Keyword.get(opts, :window_ms)
    }
  end

  @impl Plug
  def call(%{method: "OPTIONS"} = conn, _opts), do: conn

  def call(conn, opts) do
    if Application.get_env(:mdictionary, :rate_limit_enabled, true) do
      {limit, window_ms} = resolve_limits(opts)
      client_ip = extract_client_ip(conn)

      case RateLimiter.check_rate(opts.bucket, client_ip, limit, window_ms) do
        {:allow, %{limit: max_req, remaining: remaining}} ->
          conn
          |> put_resp_header("x-ratelimit-limit", Integer.to_string(max_req))
          |> put_resp_header("x-ratelimit-remaining", Integer.to_string(remaining))

        {:deny, %{limit: max_req, reset_ms: reset_ms}} ->
          retry_after = max(ceil(reset_ms / 1_000), 1)

          conn
          |> put_resp_header("x-ratelimit-limit", Integer.to_string(max_req))
          |> put_resp_header("x-ratelimit-remaining", "0")
          |> put_resp_header("retry-after", Integer.to_string(retry_after))
          |> put_status(:too_many_requests)
          |> json(%{
            error: %{
              code: "rate_limited",
              message: "Too many requests",
              details: %{retry_after: retry_after}
            }
          })
          |> halt()
      end
    else
      conn
    end
  end

  defp resolve_limits(opts) do
    cfg = Application.get_env(:mdictionary, opts.config_key, [])
    limit = opts.limit || Keyword.get(cfg, :limit, @default_limit)
    window_ms = opts.window_ms || Keyword.get(cfg, :window_ms, @default_window_ms)
    {limit, window_ms}
  end

  defp extract_client_ip(conn) do
    forwarded =
      if Application.get_env(:mdictionary, :trust_proxy_headers, false) do
        case get_req_header(conn, "x-forwarded-for") do
          [header | _] ->
            header
            |> String.split(",", parts: 2)
            |> List.first()
            |> String.trim()
            |> case do
              "" -> nil
              ip -> ip
            end

          _ ->
            nil
        end
      end

    forwarded || format_ip(conn.remote_ip)
  end

  defp format_ip(ip) when is_tuple(ip), do: ip |> :inet.ntoa() |> to_string()
  defp format_ip(_), do: "unknown"
end
