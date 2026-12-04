defmodule Mdictionary.MglId.Cache do
  @moduledoc "Tiny TTL cache (persistent_term) for the discovery document and JWKS."

  @prefix {__MODULE__, :entry}

  def get(key) do
    case :persistent_term.get({@prefix, key}, nil) do
      {value, expires_at} ->
        if System.monotonic_time(:millisecond) < expires_at, do: {:ok, value}, else: :miss

      _ ->
        :miss
    end
  end

  def put(key, value, ttl_ms) do
    :persistent_term.put({@prefix, key}, {value, System.monotonic_time(:millisecond) + ttl_ms})
    :ok
  end

  def delete(key) do
    :persistent_term.erase({@prefix, key})
    :ok
  end
end
