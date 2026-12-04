defmodule MdictionaryWeb.Plugs.Cors do
  @moduledoc """
  Allow-listed CORS plug for public MDictionary APIs (`Nomio`, `Xamt`, etc.).

  Reads allowed origins from `:cors_allowed_origins` application config.
  Wildcard `"*"` is never honored, and credentials are intentionally not enabled
  because public lookup APIs require no session cookies.
  """

  @behaviour Plug

  import Plug.Conn

  @allowed_methods "GET, POST, OPTIONS"
  @allowed_headers "content-type, accept"
  @max_age "600"

  @impl Plug
  def init(opts), do: opts

  @impl Plug
  def call(conn, _opts) do
    conn = put_vary_origin(conn)

    case get_req_header(conn, "origin") do
      [] ->
        if conn.method == "OPTIONS" do
          conn |> send_resp(:no_content, "") |> halt()
        else
          conn
        end

      [origin | _] ->
        normalized = normalize_origin(origin)

        if allowed_origin?(normalized) do
          conn =
            conn
            |> put_resp_header("access-control-allow-origin", normalized)
            |> put_resp_header("access-control-allow-methods", @allowed_methods)
            |> put_resp_header("access-control-allow-headers", @allowed_headers)
            |> put_resp_header("access-control-max-age", @max_age)

          if conn.method == "OPTIONS" do
            conn |> send_resp(:no_content, "") |> halt()
          else
            conn
          end
        else
          if conn.method == "OPTIONS" do
            conn |> send_resp(:forbidden, "") |> halt()
          else
            conn
          end
        end
    end
  end

  @doc "Parses a comma-separated CORS origin string, rejecting wildcards and non-HTTP(S) URLs."
  def parse_origins(raw) when is_binary(raw) do
    raw
    |> String.split(",", trim: true)
    |> Enum.map(&normalize_origin/1)
    |> Enum.reject(&is_nil/1)
    |> Enum.uniq()
  end

  def parse_origins(_), do: []

  defp allowed_origin?(nil), do: false

  defp allowed_origin?(origin) do
    allowed =
      Application.get_env(:mdictionary, :cors_allowed_origins, [])
      |> Enum.map(&normalize_origin/1)
      |> Enum.reject(&is_nil/1)

    origin in allowed
  end

  defp normalize_origin(origin) when is_binary(origin) do
    trimmed = origin |> String.trim() |> String.trim_trailing("/")

    if trimmed in ["", "*"] do
      nil
    else
      case URI.parse(trimmed) do
        %URI{scheme: scheme, host: host, path: path, query: nil, fragment: nil}
        when is_binary(scheme) and is_binary(host) and host != "" and path in [nil, ""] ->
          down_scheme = String.downcase(scheme)
          if down_scheme in ["http", "https"], do: trimmed, else: nil

        _ ->
          nil
      end
    end
  end

  defp normalize_origin(_), do: nil

  defp put_vary_origin(conn) do
    existing =
      conn
      |> get_resp_header("vary")
      |> Enum.flat_map(&String.split(&1, ",", trim: true))
      |> Enum.map(&String.trim/1)

    if Enum.any?(existing, &(String.downcase(&1) == "origin")) do
      conn
    else
      value = Enum.join(existing ++ ["Origin"], ", ")
      put_resp_header(conn, "vary", value)
    end
  end
end
