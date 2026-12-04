defmodule Mdictionary.Accounts.AuthAdapter do
  @moduledoc """
  Authentication adapter isolating upstream identity (e.g. mgl-id / service clients)
  from the lexicon domain.

  In production, identity must only come from verified upstream plugs via `conn.assigns`.
  Header fallback (`x-user-id`, `x-scopes`) is strictly disabled in `:prod` releases.
  """

  # Compile-time constant (safe in releases): header trust can never be enabled in :prod.
  @env Mix.env()

  @doc "External user UUID from verified assigns (or dev/test header fallback)."
  def current_user_id(conn) do
    raw =
      case Map.get(conn.assigns, :current_user_id) do
        nil -> if trust_header_auth?(), do: get_header(conn, "x-user-id"), else: nil
        value -> value
      end

    cast_uuid(raw)
  end

  @doc "Granted scopes from verified assigns (or dev/test header fallback)."
  def current_scopes(conn) do
    case Map.get(conn.assigns, :current_scopes) do
      scopes when is_list(scopes) ->
        normalize_scopes(scopes)

      _ ->
        if trust_header_auth?() do
          conn
          |> get_header("x-scopes")
          |> parse_scopes_header()
        else
          []
        end
    end
  end

  @doc "Returns true when the connection carries any user identity or scope."
  def authenticated?(conn) do
    not is_nil(current_user_id(conn)) or current_scopes(conn) != []
  end

  @doc "Authorize a required scope on a Plug.Conn. `dictionary:manage` grants all."
  def authorize(conn, scope) when is_binary(scope) do
    conn
    |> current_scopes()
    |> authorize_scopes(scope)
  end

  @doc "Authorize a required scope against a list of granted scopes."
  def authorize_scopes(scopes, required_scope)
      when is_list(scopes) and is_binary(required_scope) do
    normalized = normalize_scopes(scopes)

    if required_scope in normalized or "dictionary:manage" in normalized do
      :ok
    else
      {:error, :forbidden}
    end
  end

  def authorize_scopes(_, _), do: {:error, :forbidden}

  @doc "Validate and normalize a UUID value; returns nil for malformed input."
  defdelegate cast_uuid(value), to: Mdictionary.Validators, as: :normalize_uuid

  @doc "Normalize a list of scope strings by trimming whitespace and dropping blanks."
  def normalize_scopes(scopes) when is_list(scopes) do
    scopes
    |> Enum.filter(&is_binary/1)
    |> Enum.map(&String.trim/1)
    |> Enum.reject(&(&1 == ""))
    |> Enum.uniq()
  end

  def normalize_scopes(_), do: []

  defp trust_header_auth? do
    @env != :prod and Application.get_env(:mdictionary, :trust_header_auth, false)
  end

  defp parse_scopes_header(nil), do: []

  defp parse_scopes_header(raw) when is_binary(raw) do
    raw
    |> String.split(",", trim: true)
    |> normalize_scopes()
  end

  defp get_header(conn, name) do
    case Plug.Conn.get_req_header(conn, name) do
      [value | _] -> value
      _ -> nil
    end
  end
end
