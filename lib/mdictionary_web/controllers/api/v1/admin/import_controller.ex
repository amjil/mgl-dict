defmodule MdictionaryWeb.Api.V1.Admin.ImportController do
  use MdictionaryWeb, :controller

  action_fallback MdictionaryWeb.Api.FallbackController

  alias Mdictionary.Accounts.AuthAdapter
  alias Mdictionary.Imports
  alias Mdictionary.Imports.ImportRecord

  import MdictionaryWeb.Api.AdminParams

  def index(conn, _params) do
    batches = Imports.list_batches()
    json(conn, %{data: Enum.map(batches, &serialize_batch/1)})
  end

  def show(conn, %{"id" => id} = params) do
    status = Map.get(params, "status")

    with :ok <- validate_status_filter(status, ImportRecord.statuses()),
         %{} = batch <- Imports.get_batch(id) || {:error, :not_found} do
      page = params |> Map.get("page", "1") |> parse_positive_int(1)
      per_page = params |> Map.get("per_page", "50") |> parse_positive_int(50)

      %{records: records, meta: meta} =
        Imports.list_batch_records(batch.id,
          page: page,
          per_page: per_page,
          status: if(status in [nil, ""], do: nil, else: status)
        )

      json(conn, %{
        data: serialize_batch(batch, records: records),
        meta: meta
      })
    end
  end

  def create(conn, params) do
    content = Map.get(params, "content")
    format = Map.get(params, "format", "jsonl")
    source_id = Map.get(params, "source_id")
    name = Map.get(params, "name")
    actor_id = AuthAdapter.current_user_id(conn)

    cond do
      not is_binary(content) ->
        conn
        |> put_status(:bad_request)
        |> json(%{
          error: %{code: "missing_content", message: "content is required", details: %{}}
        })

      not is_binary(source_id) or source_id == "" ->
        {:error, :missing_source}

      true ->
        with {:ok, batch} <-
               Imports.create_batch_from_content(content, format, source_id,
                 actor_id: actor_id,
                 name: name
               ) do
          conn
          |> put_status(:created)
          |> json(%{data: serialize_batch(batch)})
        end
    end
  end

  def commit(conn, %{"id" => id} = params) do
    actor_id = AuthAdapter.current_user_id(conn)
    submit? = Map.get(params, "submit_for_review", false) in [true, "true", "1"]

    with {:ok, batch} <-
           Imports.enqueue_commit(id, actor_id: actor_id, submit_for_review: submit?) do
      conn
      |> put_status(:accepted)
      |> json(%{data: serialize_batch(batch)})
    end
  end

  defp serialize_batch(batch, opts \\ []) do
    base = %{
      id: batch.id,
      name: batch.name,
      format: batch.format,
      status: batch.status,
      source_id: batch.source_id,
      source_name: batch.source && batch.source.name,
      stats: batch.stats,
      created_at: batch.inserted_at
    }

    case Keyword.fetch(opts, :records) do
      {:ok, records} ->
        Map.put(
          base,
          :records,
          Enum.map(records, fn r ->
            %{
              id: r.id,
              row_number: r.row_number,
              status: r.status,
              error_message: r.error_message,
              entry_id: r.entry_id,
              payload: r.payload
            }
          end)
        )

      :error ->
        base
    end
  end
end
