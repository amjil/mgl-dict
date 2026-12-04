defmodule MdictionaryWeb.Api.AdminParams do
  @moduledoc """
  Shared query-parameter helpers for Admin API controllers (pagination and status filters).
  """

  @doc "Parses a strictly positive integer (`\"1abc\"` is rejected); falls back to `default`."
  def parse_positive_int(value, default) when is_binary(value) do
    case Integer.parse(value) do
      {n, ""} when n > 0 -> n
      _ -> default
    end
  end

  def parse_positive_int(value, _default) when is_integer(value) and value > 0, do: value
  def parse_positive_int(_, default), do: default

  @doc """
  Validates an optional status filter against an allow-list.

  Returns `:ok` for `nil`/`""`, or `{:error, :invalid_status_filter}` for unknown values.
  """
  def validate_status_filter(status, _allowed) when status in [nil, ""], do: :ok

  def validate_status_filter(status, allowed) when is_binary(status) do
    if status in allowed, do: :ok, else: {:error, :invalid_status_filter}
  end

  def validate_status_filter(_, _), do: {:error, :invalid_status_filter}
end
