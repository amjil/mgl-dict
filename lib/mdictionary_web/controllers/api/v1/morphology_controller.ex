defmodule MdictionaryWeb.Api.V1.MorphologyController do
  use MdictionaryWeb, :controller

  action_fallback MdictionaryWeb.Api.FallbackController

  alias Mdictionary.Search

  def lookup(conn, params) do
    form = Map.get(params, "form", "")

    with {:ok, result} <- Search.morphology_lookup(form) do
      json(conn, result)
    end
  end
end
