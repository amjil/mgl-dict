defmodule Mdictionary.Search.Indexer do
  @moduledoc """
  Rebuilds `search_documents` from published lexicon primary data.

  Search indexes are disposable and must be reconstructible from PostgreSQL.
  """

  import Ecto.Query

  alias Mdictionary.Lexicon.{
    Definition,
    Entry,
    Lemma,
    MorphologicalForm,
    SearchDocument,
    WrittenForm
  }

  alias Mdictionary.Repo
  alias Mdictionary.Workers.{IndexEntry, RebuildSearchIndex}

  @rebuild_batch_size 500
  @short_definition_max_len 80

  @doc "Enqueue Oban job to index one entry. Participates in the caller's Repo transaction if active."
  def enqueue_entry(entry_id) when is_binary(entry_id) do
    %{entry_id: entry_id}
    |> IndexEntry.new()
    |> Oban.insert()
  end

  @doc "Add an Oban IndexEntry insert step to an Ecto.Multi (Transactional Outbox)."
  def enqueue_entry_multi(multi, name, entry_id_fun) when is_function(entry_id_fun, 1) do
    Oban.insert(multi, name, fn changes ->
      %{entry_id: entry_id_fun.(changes)}
      |> IndexEntry.new()
    end)
  end

  @doc "Synchronously rebuild search documents for one entry (row-locked, batch inserted)."
  def index_entry(entry_id) when is_binary(entry_id) do
    with {:ok, uuid} <- Mdictionary.Validators.cast_uuid(entry_id) do
      Repo.transaction(fn ->
        # Serialize concurrent indexers per entry_id to prevent duplicate rows under READ COMMITTED.
        entry =
          from(e in Entry,
            where: e.id == ^uuid,
            lock: "FOR UPDATE"
          )
          |> Repo.one()

        from(d in SearchDocument, where: d.entry_id == ^uuid) |> Repo.delete_all()

        case entry do
          nil ->
            :not_found

          %Entry{status: "published", deleted_at: nil} = entry ->
            entry = Repo.preload(entry, lemmas: [:written_forms, :morphological_forms])
            {short_def, pos_code} = fetch_primary_definition_summary(entry.id)
            now = DateTime.utc_now() |> DateTime.truncate(:microsecond)

            rows =
              entry.lemmas
              |> Enum.flat_map(&docs_for_lemma(entry, &1, short_def, pos_code))
              |> Enum.map(fn doc ->
                Map.merge(doc, %{
                  id: Ecto.UUID.generate(),
                  inserted_at: now,
                  updated_at: now
                })
              end)

            if rows == [] do
              0
            else
              {count, _} = Repo.insert_all(SearchDocument, rows)
              count
            end

          _other ->
            0
        end
      end)
      |> case do
        {:ok, :not_found} -> {:error, :not_found}
        {:ok, count} -> {:ok, count}
        {:error, reason} -> {:error, reason}
      end
    else
      :error -> {:error, :not_found}
    end
  end

  def topic, do: "search_index"

  @doc "Return published entry count vs indexed entry/document counts."
  def stats do
    published_entries =
      from(e in Entry, where: e.status == "published" and is_nil(e.deleted_at))
      |> Repo.aggregate(:count)

    indexed_entries =
      from(sd in SearchDocument, select: count(sd.entry_id, :distinct))
      |> Repo.one() || 0

    document_count = Repo.aggregate(SearchDocument, :count)

    %{
      published_entries: published_entries,
      indexed_entries: indexed_entries,
      document_count: document_count
    }
  end

  @doc "Enqueue a deduplicated Oban job to rebuild the entire search index."
  def enqueue_rebuild_all(opts \\ []) do
    actor_id = Mdictionary.Validators.normalize_uuid(Keyword.get(opts, :actor_id))

    %{actor_id: actor_id}
    |> RebuildSearchIndex.new()
    |> Oban.insert()
  end

  @doc "Rebuild search documents for all published entries in keyset-paginated chunks."
  def rebuild_all do
    cleanup_stale_documents()
    rebuild_chunks(nil, 0)
  end

  defp cleanup_stale_documents do
    from(sd in SearchDocument,
      join: e in Entry,
      on: e.id == sd.entry_id,
      where: e.status != "published" or not is_nil(e.deleted_at)
    )
    |> Repo.delete_all()
  end

  defp rebuild_chunks(cursor, total) do
    query =
      from(e in Entry,
        where: e.status == "published" and is_nil(e.deleted_at),
        order_by: [asc: e.id],
        limit: @rebuild_batch_size,
        select: e.id
      )

    query =
      if cursor do
        where(query, [e], e.id > ^cursor)
      else
        query
      end

    case Repo.all(query) do
      [] ->
        {:ok, total}

      ids ->
        result =
          Enum.reduce_while(ids, {:ok, total}, fn id, {:ok, acc} ->
            case index_entry(id) do
              {:ok, n} -> {:cont, {:ok, acc + n}}
              {:error, :not_found} -> {:cont, {:ok, acc}}
              {:error, reason} -> {:halt, {:error, reason}}
            end
          end)

        case result do
          {:ok, next_total} -> rebuild_chunks(List.last(ids), next_total)
          {:error, reason} -> {:error, reason}
        end
    end
  end

  defp fetch_primary_definition_summary(entry_id) do
    from(d in Definition,
      left_join: p in assoc(d, :part_of_speech),
      where: d.entry_id == ^entry_id and d.status == "published",
      order_by: [asc: d.sense_number],
      limit: 1,
      select: {d.definition_text, p.code}
    )
    |> Repo.one()
    |> case do
      {text, pos} -> {truncate(text, @short_definition_max_len), pos}
      nil -> {nil, nil}
    end
  end

  defp docs_for_lemma(entry, %Lemma{} = lemma, short_def, pos_code) do
    base = %{
      entry_id: entry.id,
      lemma_text: lemma.lemma_text,
      script_code: lemma.script_code,
      is_verified: entry.is_verified,
      part_of_speech: pos_code,
      short_definition: short_def
    }

    primary = [
      Map.merge(base, %{
        form_text: lemma.lemma_text,
        search_key: lemma.search_key,
        normalized_text: lemma.normalized_text,
        match_kind: "lemma",
        payload: %{
          "lemma_id" => lemma.id,
          "script_code" => lemma.script_code,
          "form_text" => lemma.lemma_text
        }
      })
    ]

    variants =
      (lemma.written_forms || [])
      |> Enum.filter(&(&1.review_status == "approved"))
      |> Enum.map(fn %WrittenForm{} = w ->
        Map.merge(base, %{
          form_text: w.form_text,
          search_key: w.search_key,
          normalized_text: w.normalized_text,
          match_kind: "variant",
          payload: %{
            "lemma_id" => lemma.id,
            "script_code" => lemma.script_code,
            "form_text" => w.form_text,
            "form_type" => w.form_type
          }
        })
      end)

    morphs =
      (lemma.morphological_forms || [])
      |> Enum.filter(&(&1.review_status == "approved"))
      |> Enum.map(fn %MorphologicalForm{} = m ->
        Map.merge(base, %{
          form_text: m.form_text,
          search_key: m.search_key,
          normalized_text: m.normalized_text,
          match_kind: "morphology",
          payload: %{
            "lemma_id" => lemma.id,
            "script_code" => lemma.script_code,
            "form_text" => m.form_text,
            "grammatical_tag_id" => m.grammatical_tag_id,
            "confidence" => m.confidence && Decimal.to_string(m.confidence)
          }
        })
      end)

    primary ++ variants ++ morphs
  end

  defp truncate(text, max) when is_binary(text) do
    if String.length(text) <= max, do: text, else: String.slice(text, 0, max) <> "…"
  end

  defp truncate(_, _), do: nil
end
