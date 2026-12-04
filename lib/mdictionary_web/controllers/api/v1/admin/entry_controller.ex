defmodule MdictionaryWeb.Api.V1.Admin.EntryController do
  use MdictionaryWeb, :controller

  action_fallback MdictionaryWeb.Api.FallbackController

  alias Mdictionary.Accounts.AuthAdapter
  alias Mdictionary.Lexicon

  import MdictionaryWeb.Api.AdminParams

  def index(conn, params) do
    q = Map.get(params, "q", "")
    status = Map.get(params, "status")
    page = params |> Map.get("page", "1") |> parse_positive_int(1)
    per_page = params |> Map.get("per_page", "50") |> parse_positive_int(50)

    with :ok <- validate_status_filter(status, Mdictionary.Lexicon.Entry.statuses()) do
      %{entries: entries, meta: meta} =
        Lexicon.list_entries_paginated(
          q: q,
          status: if(status in [nil, ""], do: nil, else: status),
          page: page,
          per_page: per_page
        )

      json(conn, %{data: Enum.map(entries, &serialize/1), meta: meta})
    end
  end

  def show(conn, %{"id" => id}) do
    with {:ok, entry} <- fetch_entry(id) do
      json(conn, %{data: serialize(entry)})
    end
  end

  def create(conn, params) do
    attrs = Map.get(params, "entry", params)
    actor_id = AuthAdapter.current_user_id(conn)

    with {:ok, entry} <- Lexicon.create_entry(attrs, actor_id: actor_id) do
      conn
      |> put_status(:created)
      |> json(%{data: serialize(entry)})
    end
  end

  def update(conn, %{"id" => id} = params) do
    attrs = Map.get(params, "entry", params)
    actor_id = AuthAdapter.current_user_id(conn)

    with {:ok, entry} <- fetch_entry(id),
         {:ok, entry} <- Lexicon.update_entry(entry, attrs, actor_id: actor_id) do
      json(conn, %{data: serialize(entry)})
    end
  end

  def submit(conn, %{"id" => id}) do
    actor_id = AuthAdapter.current_user_id(conn)

    with {:ok, entry} <- fetch_entry(id),
         {:ok, entry} <- Lexicon.submit_for_review(entry, actor_id: actor_id) do
      json(conn, %{data: serialize(entry)})
    end
  end

  def approve(conn, %{"id" => id} = params) do
    actor_id = AuthAdapter.current_user_id(conn)
    comment = Map.get(params, "comment")

    with {:ok, entry} <- fetch_entry(id),
         {:ok, entry} <- Lexicon.approve_entry(entry, actor_id: actor_id, comment: comment) do
      json(conn, %{data: serialize(entry)})
    end
  end

  def reject(conn, %{"id" => id} = params) do
    actor_id = AuthAdapter.current_user_id(conn)
    comment = Map.get(params, "comment")

    with {:ok, entry} <- fetch_entry(id),
         {:ok, entry} <- Lexicon.reject_entry(entry, actor_id: actor_id, comment: comment) do
      json(conn, %{data: serialize(entry)})
    end
  end

  def revisions(conn, %{"id" => id}) do
    with {:ok, _entry} <- fetch_entry(id) do
      revisions = Lexicon.list_revisions(id)

      json(conn, %{
        data:
          Enum.map(revisions, fn r ->
            %{
              id: r.id,
              revision_number: r.revision_number,
              change_summary: r.change_summary,
              changed_by: r.changed_by,
              created_at: r.inserted_at,
              snapshot: r.snapshot
            }
          end)
      })
    end
  end

  defp fetch_entry(id) do
    case Lexicon.get_entry(id) do
      nil -> {:error, :not_found}
      entry -> {:ok, entry}
    end
  end

  defp serialize(entry) do
    primary = Enum.find(entry.lemmas || [], & &1.is_primary) || List.first(entry.lemmas || [])
    definition = Enum.min_by(entry.definitions || [], & &1.sense_number, fn -> nil end)

    %{
      id: entry.id,
      entry_code: entry.entry_code,
      status: entry.status,
      verified: entry.is_verified,
      published_at: entry.published_at,
      lemma: primary && primary.lemma_text,
      script: primary && primary.script_code,
      definition: definition && definition.definition_text,
      part_of_speech: definition && definition.part_of_speech && definition.part_of_speech.code,
      updated_at: entry.updated_at
    }
  end
end
