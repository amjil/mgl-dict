defmodule Mdictionary.MglId.Transactions do
  @moduledoc """
  OIDC login transactions stored in the encrypted, signed Plug session cookie.

  Several concurrent transactions are kept so a second tab does not overwrite
  an earlier `state` / PKCE verifier. Each transaction is single use.
  """

  @session_key :mgl_oidc_txns
  # Cookie sessions are capped at ~4KB, so keep only a few concurrent transactions.
  @max_txns 3

  def put(conn, txn) when is_map(txn) do
    txns =
      conn
      |> Plug.Conn.get_session(@session_key)
      |> List.wrap()
      |> prune_expired()
      |> Kernel.++([txn])
      |> Enum.take(-@max_txns)

    Plug.Conn.put_session(conn, @session_key, txns)
  end

  @doc "Removes and returns the transaction matching `state`."
  def take(conn, state) when is_binary(state) do
    now = DateTime.utc_now()
    txns = conn |> Plug.Conn.get_session(@session_key) |> List.wrap() |> prune_expired(now)

    case Enum.split_with(txns, &(&1["state"] == state)) do
      {[txn | _], rest} -> {Plug.Conn.put_session(conn, @session_key, rest), {:ok, txn}}
      {[], rest} -> {Plug.Conn.put_session(conn, @session_key, rest), {:error, :not_found}}
    end
  end

  def take(conn, _), do: {conn, {:error, :not_found}}

  defp prune_expired(txns, now \\ DateTime.utc_now()) do
    Enum.reject(txns, &expired?(&1, now))
  end

  defp expired?(%{"expires_at" => iso}, now) when is_binary(iso) do
    case DateTime.from_iso8601(iso) do
      {:ok, expires_at, _} -> DateTime.compare(now, expires_at) == :gt
      _ -> true
    end
  end

  defp expired?(_, _), do: true
end
