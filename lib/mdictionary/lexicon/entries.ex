defmodule Mdictionary.Lexicon.Entries do
  @moduledoc false

  import Ecto.Query

  alias Ecto.Multi
  alias Mdictionary.Lexicon.{Definition, Entry, Lemma, ReviewTask, SearchDocument, Support}
  alias Mdictionary.MongolianText
  alias Mdictionary.Repo
  alias Mdictionary.Search.Indexer
  alias Mdictionary.Validators

  def list_entries(opts \\ []) do
    status = Keyword.get(opts, :status)
    limit = Keyword.get(opts, :limit, 50)

    Entry
    |> then(fn q -> if status, do: where(q, [e], e.status == ^status), else: q end)
    |> where([e], is_nil(e.deleted_at))
    |> order_by([e], desc: e.updated_at)
    |> limit(^limit)
    |> preload([:lemmas, definitions: :part_of_speech, entry_sources: :source])
    |> Repo.all()
  end

  def count_entries(opts \\ []) do
    status = Keyword.get(opts, :status)

    Entry
    |> then(fn q -> if status, do: where(q, [e], e.status == ^status), else: q end)
    |> where([e], is_nil(e.deleted_at))
    |> Repo.aggregate(:count)
  end

  def entry_status_counts do
    counts =
      from(e in Entry,
        where: is_nil(e.deleted_at),
        group_by: e.status,
        select: {e.status, count(e.id)}
      )
      |> Repo.all()
      |> Map.new()

    total = counts |> Map.values() |> Enum.sum()

    %{
      total: total,
      draft: Map.get(counts, "draft", 0),
      pending_review: Map.get(counts, "pending_review", 0),
      published: Map.get(counts, "published", 0),
      rejected: Map.get(counts, "rejected", 0),
      archived: Map.get(counts, "archived", 0)
    }
  end

  def list_entries_paginated(opts \\ []) do
    page = max(Keyword.get(opts, :page, 1), 1)
    per_page = opts |> Keyword.get(:per_page, 30) |> min(100) |> max(1)
    status = Keyword.get(opts, :status)
    query_text = opts |> Keyword.get(:q, "") |> to_string() |> String.trim()
    offset = (page - 1) * per_page

    base =
      from(e in Entry, where: is_nil(e.deleted_at))
      |> maybe_filter_entry_status(status)
      |> maybe_filter_entry_query(query_text)

    total = Repo.aggregate(base, :count)

    rows =
      base
      |> order_by([e], desc: e.updated_at, asc: e.id)
      |> limit(^(per_page + 1))
      |> offset(^offset)
      |> preload([:lemmas, definitions: :part_of_speech, entry_sources: :source])
      |> Repo.all()

    has_more = length(rows) > per_page
    entries = Enum.take(rows, per_page)

    %{
      entries: entries,
      meta: %{
        page: page,
        per_page: per_page,
        total: total,
        total_pages: max(ceil(total / per_page), 1),
        has_more: has_more
      }
    }
  end

  def get_entry(id) do
    with {:ok, uuid} <- Validators.cast_uuid(id) do
      Entry
      |> where([e], e.id == ^uuid and is_nil(e.deleted_at))
      |> preload([
        :lemmas,
        :examples,
        :etymologies,
        definitions: :part_of_speech,
        entry_sources: :source,
        lemmas: [:written_forms, :pronunciations, morphological_forms: :grammatical_tag]
      ])
      |> Repo.one()
    else
      :error -> nil
    end
  end

  def get_entry!(id) do
    Entry
    |> where([e], e.id == ^id and is_nil(e.deleted_at))
    |> preload([
      :lemmas,
      :examples,
      :etymologies,
      definitions: :part_of_speech,
      entry_sources: :source,
      lemmas: [:written_forms, :pronunciations, morphological_forms: :grammatical_tag]
    ])
    |> Repo.one!()
  end

  @doc """
  Returns a published entry for public consumption.

  Only reviewed child records are kept: examples, etymologies and morphological
  forms whose `review_status` is not `"approved"` are dropped from the result.
  """
  def get_published_entry(id) do
    with {:ok, uuid} <- Validators.cast_uuid(id) do
      Entry
      |> where([e], e.id == ^uuid and e.status == "published" and is_nil(e.deleted_at))
      |> preload([
        :examples,
        :etymologies,
        definitions: :part_of_speech,
        entry_sources: :source,
        lemmas: [:written_forms, :pronunciations, morphological_forms: :grammatical_tag]
      ])
      |> Repo.one()
      |> case do
        nil -> nil
        entry -> keep_approved_children(entry)
      end
    else
      :error -> nil
    end
  end

  @doc """
  Creates a lexicon entry with optional primary lemma, definition, and source.

  Options:
  - `:actor_id` - actor UUID for audit/revision metadata
  - `:preload` - whether to preload full entry associations on return (default `true`)
  - `:submit_for_review` - create directly in `"pending_review"` with a review task in the same transaction (default `false`)
  """
  def create_entry(attrs, opts \\ []) do
    attrs = Support.stringify_keys(attrs)
    actor_id = Validators.normalize_uuid(Keyword.get(opts, :actor_id))
    preload? = Keyword.get(opts, :preload, true)
    submit? = Keyword.get(opts, :submit_for_review, false)

    lemma_text = Map.get(attrs, "lemma_text")
    definition_text = Map.get(attrs, "definition_text")
    part_of_speech = Map.get(attrs, "part_of_speech")
    part_of_speech_id = Support.blank_nil(Map.get(attrs, "part_of_speech_id"))
    source_id = Map.get(attrs, "source_id")

    initial_status = if submit?, do: "pending_review", else: "draft"

    entry_changeset =
      %Entry{}
      |> Entry.editable_changeset(attrs)
      |> Ecto.Changeset.put_change(:status, initial_status)
      |> Support.maybe_put_change(:created_by, actor_id)
      |> Support.maybe_put_change(:updated_by, actor_id)

    multi =
      Multi.new()
      |> Multi.insert(:entry, entry_changeset)
      |> Multi.run(:lemma, fn repo, %{entry: entry} ->
        if is_binary(lemma_text) and lemma_text != "" do
          %Lemma{}
          |> Lemma.changeset(%{
            entry_id: entry.id,
            lemma_text: lemma_text,
            language_code: Map.get(attrs, "language_code") || "mn",
            script_code: Map.get(attrs, "script_code") || "Mong",
            is_primary: true
          })
          |> repo.insert()
        else
          {:ok, nil}
        end
      end)
      |> Multi.run(:definition, fn repo, %{entry: entry} ->
        if is_binary(definition_text) and definition_text != "" do
          pos_id =
            cond do
              is_binary(part_of_speech_id) ->
                part_of_speech_id

              is_binary(part_of_speech) and part_of_speech != "" ->
                Support.ensure_part_of_speech!(part_of_speech).id

              true ->
                nil
            end

          %Definition{}
          |> Definition.changeset(%{
            entry_id: entry.id,
            definition_text: definition_text,
            part_of_speech_id: pos_id,
            source_id: Support.blank_nil(source_id),
            definition_language_code: "mn",
            sense_number: 1,
            status: "draft"
          })
          |> repo.insert()
        else
          {:ok, nil}
        end
      end)
      |> Multi.run(:entry_source, fn repo, %{entry: entry} ->
        Support.maybe_upsert_entry_source(repo, entry, attrs)
      end)
      |> Multi.run(:revision, fn repo, %{entry: entry} ->
        summary = if submit?, do: "submit", else: "create"
        Support.create_revision(repo, entry, summary, actor_id)
      end)

    multi =
      if submit? do
        Multi.run(multi, :review_task, fn repo, %{entry: entry, revision: revision} ->
          %ReviewTask{}
          |> ReviewTask.changeset(%{
            entry_id: entry.id,
            revision_id: revision.id,
            status: "pending"
          })
          |> repo.insert()
        end)
      else
        multi
      end

    multi
    |> Repo.transaction()
    |> case do
      {:ok, %{entry: entry}} ->
        {:ok, if(preload?, do: get_entry!(entry.id), else: entry)}

      {:error, _step, reason, _} ->
        {:error, reason}
    end
  end

  def update_entry(%Entry{} = entry, attrs, opts \\ []) do
    attrs = Support.stringify_keys(attrs)
    actor_id = Validators.normalize_uuid(Keyword.get(opts, :actor_id))

    Multi.new()
    |> Multi.run(:locked_entry, fn repo, _ -> Support.lock_entry(repo, entry.id) end)
    |> Multi.run(:entry, fn repo, %{locked_entry: locked} ->
      changeset =
        locked
        |> Entry.editable_changeset(attrs)
        |> Support.maybe_put_change(:updated_by, actor_id)

      changeset =
        if locked.status == "published" do
          Ecto.Changeset.put_change(changeset, :status, "pending_review")
        else
          changeset
        end

      repo.update(changeset)
    end)
    |> Multi.run(:lemma, fn repo, %{entry: updated} ->
      maybe_upsert_primary_lemma(repo, updated, attrs)
    end)
    |> Multi.run(:definition, fn repo, %{entry: updated} ->
      maybe_upsert_primary_definition(repo, updated, attrs)
    end)
    |> Multi.run(:entry_source, fn repo, %{entry: updated} ->
      Support.maybe_upsert_entry_source(repo, updated, attrs)
    end)
    |> Multi.run(:revision, fn repo, %{locked_entry: locked, entry: updated} ->
      summary = if locked.status == "published", do: "edit_published", else: "edit"
      Support.create_revision(repo, updated, summary, actor_id)
    end)
    |> Multi.run(:review_task, fn repo,
                                  %{locked_entry: locked, entry: updated, revision: revision} ->
      if locked.status == "published" do
        %ReviewTask{}
        |> ReviewTask.changeset(%{
          entry_id: updated.id,
          revision_id: revision.id,
          status: "pending"
        })
        |> repo.insert()
      else
        {:ok, nil}
      end
    end)
    |> Multi.run(:clear_search_docs, fn repo, %{locked_entry: locked, entry: updated} ->
      if locked.status == "published" do
        {deleted, _} =
          from(sd in SearchDocument, where: sd.entry_id == ^updated.id)
          |> repo.delete_all()

        {:ok, deleted}
      else
        {:ok, 0}
      end
    end)
    |> Multi.run(:index_job, fn _repo, %{locked_entry: locked, entry: updated} ->
      if locked.status == "published" do
        Indexer.enqueue_entry(updated.id)
      else
        {:ok, nil}
      end
    end)
    |> Repo.transaction()
    |> case do
      {:ok, %{entry: updated}} -> {:ok, get_entry!(updated.id)}
      {:error, _step, reason, _} -> {:error, reason}
    end
  end

  def change_entry(%Entry{} = entry, attrs \\ %{}) do
    Entry.editable_changeset(entry, attrs)
  end

  def primary_lemma(%Entry{} = entry) do
    Enum.find(entry.lemmas || [], & &1.is_primary) || List.first(entry.lemmas || [])
  end

  def list_published_target_codes(opts \\ []) do
    limit = opts |> Keyword.get(:limit, 200) |> min(500) |> max(1)

    from(e in Entry,
      where: e.status == "published" and is_nil(e.deleted_at),
      order_by: [asc: e.entry_code],
      limit: ^limit,
      select: %{id: e.id, entry_code: e.entry_code}
    )
    |> Repo.all()
  end

  @doc """
  Search published entries for relation target selection by lemma prefix or entry_code.
  """
  def search_relation_targets(query_text \\ "", opts \\ []) do
    limit = opts |> Keyword.get(:limit, 40) |> min(100) |> max(1)
    exclude_id = Keyword.get(opts, :exclude_id)
    text = query_text |> to_string() |> String.trim()

    base =
      from(e in Entry,
        left_join: l in Lemma,
        on: l.entry_id == e.id and l.is_primary == true,
        where: e.status == "published" and is_nil(e.deleted_at)
      )
      |> then(fn q ->
        case Validators.cast_uuid(exclude_id) do
          {:ok, uuid} -> where(q, [e], e.id != ^uuid)
          :error -> q
        end
      end)

    query =
      if text == "" do
        base
      else
        nfc = MongolianText.normalize_unicode(text)
        key = MongolianText.to_search_key(text)
        code_pattern = "%#{Support.escape_like(text)}%"
        key_pattern = "#{Support.escape_like(key)}%"
        nfc_pattern = "#{Support.escape_like(nfc)}%"

        where(
          base,
          [e, l],
          ilike(e.entry_code, ^code_pattern) or like(l.search_key, ^key_pattern) or
            like(l.normalized_text, ^nfc_pattern)
        )
      end

    query
    |> order_by([e, l], asc: l.lemma_text, asc: e.entry_code)
    |> limit(^limit)
    |> select([e, l], %{id: e.id, entry_code: e.entry_code, lemma_text: l.lemma_text})
    |> Repo.all()
  end

  @doc "Lists published entries for the public dictionary discovery showcase."
  def list_featured_published_entries(opts \\ []) do
    limit = opts |> Keyword.get(:limit, 12) |> min(50) |> max(1)

    published_defs =
      from(d in Definition,
        where: d.status == "published",
        order_by: [asc: d.sense_number],
        preload: [:part_of_speech]
      )

    from(e in Entry,
      where: e.status == "published" and is_nil(e.deleted_at),
      order_by: [desc: e.is_verified, desc: e.published_at, desc: e.inserted_at, asc: e.id],
      limit: ^limit
    )
    |> preload([:lemmas, definitions: ^published_defs])
    |> Repo.all()
  end

  @doc "Returns a random published entry UUID using indexed offset sampling."
  def random_published_entry_id(opts \\ []) do
    exclude_id = Keyword.get(opts, :exclude_id)

    base =
      from(e in Entry, where: e.status == "published" and is_nil(e.deleted_at))
      |> then(fn q ->
        case Validators.cast_uuid(exclude_id) do
          {:ok, uuid} -> where(q, [e], e.id != ^uuid)
          :error -> q
        end
      end)

    case Repo.aggregate(base, :count) do
      0 ->
        nil

      total ->
        offset = :rand.uniform(total) - 1

        base
        |> order_by([e], asc: e.id)
        |> offset(^offset)
        |> limit(1)
        |> select([e], e.id)
        |> Repo.one()
    end
  end

  ## Private helpers

  defp maybe_filter_entry_status(query, status) when is_binary(status) do
    if status in Entry.statuses(), do: where(query, [e], e.status == ^status), else: query
  end

  defp maybe_filter_entry_status(query, _), do: query

  defp maybe_filter_entry_query(query, ""), do: query

  defp maybe_filter_entry_query(query, text) do
    nfc = MongolianText.normalize_unicode(text)
    key = MongolianText.to_search_key(text)

    code_pattern = "%#{Support.escape_like(text)}%"
    key_pattern = "#{Support.escape_like(key)}%"
    nfc_pattern = "#{Support.escape_like(nfc)}%"

    lemma_matches =
      from(l in Lemma,
        where: like(l.search_key, ^key_pattern) or like(l.normalized_text, ^nfc_pattern),
        select: l.entry_id
      )

    where(query, [e], ilike(e.entry_code, ^code_pattern) or e.id in subquery(lemma_matches))
  end

  defp keep_approved_children(entry) do
    %{
      entry
      | definitions:
          entry.definitions
          |> Enum.filter(&(&1.status == "published"))
          |> Enum.sort_by(& &1.sense_number),
        examples: Enum.filter(entry.examples, &approved?/1),
        etymologies: Enum.filter(entry.etymologies, &approved?/1),
        lemmas:
          Enum.map(entry.lemmas, fn lemma ->
            %{
              lemma
              | written_forms: Enum.filter(lemma.written_forms, &approved?/1),
                morphological_forms: Enum.filter(lemma.morphological_forms, &approved?/1),
                pronunciations: Enum.filter(lemma.pronunciations, &approved?/1)
            }
          end)
    }
  end

  defp approved?(%{review_status: "approved"}), do: true
  defp approved?(_), do: false

  defp maybe_upsert_primary_lemma(repo, entry, attrs) do
    lemma_text = Map.get(attrs, "lemma_text")

    cond do
      not is_binary(lemma_text) or lemma_text == "" ->
        {:ok, nil}

      primary =
          repo.one(
            from(l in Lemma, where: l.entry_id == ^entry.id and l.is_primary == true, limit: 1)
          ) ->
        primary
        |> Lemma.changeset(%{lemma_text: lemma_text})
        |> repo.update()

      true ->
        %Lemma{}
        |> Lemma.changeset(%{
          entry_id: entry.id,
          lemma_text: lemma_text,
          language_code: Map.get(attrs, "language_code") || "mn",
          script_code: Map.get(attrs, "script_code") || "Mong",
          is_primary: true
        })
        |> repo.insert()
    end
  end

  # A source change must apply even when the caller sends no definition text.
  defp update_primary_definition_source(repo, entry, attrs) do
    case Support.blank_nil(Map.get(attrs, "source_id")) do
      nil ->
        {:ok, nil}

      source_id ->
        primary =
          repo.one(
            from(d in Definition,
              where: d.entry_id == ^entry.id,
              order_by: [asc: d.sense_number],
              limit: 1
            )
          )

        case primary do
          nil -> {:ok, nil}
          def -> def |> Definition.changeset(%{source_id: source_id}) |> repo.update()
        end
    end
  end

  defp maybe_upsert_primary_definition(repo, entry, attrs) do
    definition_text = Map.get(attrs, "definition_text")
    part_of_speech = Map.get(attrs, "part_of_speech")

    cond do
      not is_binary(definition_text) or definition_text == "" ->
        update_primary_definition_source(repo, entry, attrs)

      true ->
        pos_id =
          if is_binary(part_of_speech) and part_of_speech != "" do
            Support.ensure_part_of_speech!(part_of_speech).id
          end

        case repo.one(
               from(d in Definition,
                 where: d.entry_id == ^entry.id,
                 order_by: [asc: d.sense_number],
                 limit: 1
               )
             ) do
          nil ->
            %Definition{}
            |> Definition.changeset(%{
              entry_id: entry.id,
              definition_text: definition_text,
              part_of_speech_id: pos_id,
              source_id: Support.blank_nil(Map.get(attrs, "source_id")),
              status: "draft"
            })
            |> repo.insert()

          def ->
            def
            |> Definition.changeset(%{
              definition_text: definition_text,
              part_of_speech_id: pos_id || def.part_of_speech_id,
              source_id: Support.blank_nil(Map.get(attrs, "source_id")) || def.source_id
            })
            |> repo.update()
        end
    end
  end
end
