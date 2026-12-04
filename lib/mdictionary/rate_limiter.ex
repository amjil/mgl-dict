defmodule Mdictionary.RateLimiter do
  @moduledoc """
  Lightweight ETS-backed fixed-window rate limiter with periodic bucket pruning.
  """
  use GenServer

  @table :mdictionary_rate_limits
  @prune_interval_ms :timer.minutes(5)

  def start_link(opts \\ []) do
    GenServer.start_link(__MODULE__, opts, name: __MODULE__)
  end

  @doc """
  Consumes one request slot for `{bucket, identifier}` within `window_ms`.

  Returns `{:allow, meta}` or `{:deny, meta}` where `meta` contains
  `:limit`, `:remaining`, and `:reset_ms`.
  """
  def check_rate(bucket, identifier, limit, window_ms)
      when is_binary(bucket) and is_binary(identifier) and is_integer(limit) and limit > 0 and
             is_integer(window_ms) and window_ms > 0 do
    now_ms = System.system_time(:millisecond)
    window_id = div(now_ms, window_ms)
    expires_at = (window_id + 1) * window_ms
    reset_ms = max(expires_at - now_ms, 1)
    key = {bucket, identifier, window_id}

    count = :ets.update_counter(@table, key, {2, 1}, {key, 0, expires_at})

    if count <= limit do
      {:allow, %{limit: limit, remaining: limit - count, reset_ms: reset_ms}}
    else
      {:deny, %{limit: limit, remaining: 0, reset_ms: reset_ms}}
    end
  end

  @doc "Clears all rate-limit counters (intended for tests)."
  def reset! do
    if :ets.whereis(@table) != :undefined do
      :ets.delete_all_objects(@table)
    end

    :ok
  end

  @impl true
  def init(_opts) do
    :ets.new(@table, [:named_table, :public, :set, write_concurrency: true])
    schedule_prune()
    {:ok, %{}}
  end

  @impl true
  def handle_info(:prune, state) do
    now_ms = System.system_time(:millisecond)
    # Match spec: delete all `{key, count, expires_at}` where `expires_at < now_ms`.
    :ets.select_delete(@table, [{{:_, :_, :"$1"}, [{:<, :"$1", now_ms}], [true]}])
    schedule_prune()
    {:noreply, state}
  end

  defp schedule_prune do
    Process.send_after(self(), :prune, @prune_interval_ms)
  end
end
