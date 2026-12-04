defmodule MdictionaryWeb.Api.V1.SearchController do
  use MdictionaryWeb, :controller

  action_fallback MdictionaryWeb.Api.FallbackController

  alias Mdictionary.Search

  def index(conn, params) do
    q = Map.get(params, "q", "")
    match = Map.get(params, "match", "auto")
    limit = params |> Map.get("limit", "20") |> parse_int(20)

    include_definitions =
      case Map.get(params, "include_definitions", "true") do
        "false" -> false
        false -> false
        _ -> true
      end

    cursor = Map.get(params, "cursor")

    with {:ok, result} <-
           Search.search(q,
             match: match,
             limit: limit,
             cursor: cursor,
             include_definitions: include_definitions
           ) do
      json(conn, result)
    end
  end

  defp parse_int(value, default) when is_binary(value) do
    case Integer.parse(value) do
      {n, _} -> n
      :error -> default
    end
  end

  defp parse_int(value, _default) when is_integer(value), do: value
  defp parse_int(_, default), do: default
end
