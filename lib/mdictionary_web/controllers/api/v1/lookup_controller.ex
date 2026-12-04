defmodule MdictionaryWeb.Api.V1.LookupController do
  use MdictionaryWeb, :controller

  action_fallback MdictionaryWeb.Api.FallbackController

  alias Mdictionary.Lookup

  import MdictionaryWeb.Api.AdminParams, only: [parse_positive_int: 2]

  @doc "Unified lookup endpoint supporting both POST JSON body and GET query parameters."
  def lookup(conn, params) do
    q = Map.get(params, "q", "")
    script = Map.get(params, "script", "auto")
    limit = params |> Map.get("limit", "5") |> parse_positive_int(5)
    include_examples = parse_bool(Map.get(params, "include_examples", true), true)

    with {:ok, result} <-
           Lookup.lookup(q,
             limit: limit,
             script: script,
             include_examples: include_examples
           ) do
      json(conn, result)
    end
  end

  @doc "Fallback handler for CORS preflight OPTIONS requests."
  def options(conn, _params), do: send_resp(conn, :no_content, "")

  defp parse_bool(val, _default) when val in [false, "false", "0", 0], do: false
  defp parse_bool(val, _default) when val in [true, "true", "1", 1], do: true
  defp parse_bool(_, default), do: default
end
