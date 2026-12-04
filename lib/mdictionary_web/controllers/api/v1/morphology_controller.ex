defmodule MdictionaryWeb.Api.V1.MorphologyController do
  use MdictionaryWeb, :controller

  action_fallback MdictionaryWeb.Api.FallbackController

  alias Mdictionary.Search

  import MdictionaryWeb.Api.AdminParams, only: [parse_positive_int: 2]

  def lookup(conn, params) do
    form = Map.get(params, "form", "")
    limit = params |> Map.get("limit", "20") |> parse_positive_int(20)

    cursor = Map.get(params, "cursor")

    with {:ok, result} <- Search.morphology_lookup(form, limit: limit, cursor: cursor) do
      json(conn, result)
    end
  end
end
