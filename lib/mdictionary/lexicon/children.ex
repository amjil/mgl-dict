defmodule Mdictionary.Lexicon.Children do
  @moduledoc false

  import Ecto.Query

  alias Mdictionary.Audit

  alias Mdictionary.Lexicon.{
    Definition,
    Entry,
    Etymology,
    Example,
    Lemma,
    LexicalRelation,
    MorphologicalForm,
    Pronunciation,
    Support,
    WrittenForm
  }

  alias Mdictionary.Repo
  alias Mdictionary.Search.Indexer
  alias Mdictionary.Validators

  ## Relations queries

  def relations_for(entry_id, type \\ nil) do
    with {:ok, uuid} <- Validators.cast_uuid(entry_id) do
      query =
        from(r in LexicalRelation,
          where: r.source_entry_id == ^uuid or (r.is_symmetric and r.target_entry_id == ^uuid),
          preload: [target_entry: :lemmas, source_entry: :lemmas]
        )

      query = if type, do: where(query, [r], r.relation_type == ^type), else: query
      Repo.all(query)
    else
      :error -> []
    end
  end

  @doc """
  Relations visible to the public: approved, and both endpoints are published.
  """
  def public_relations_for(entry_id, type \\ nil) do
    with {:ok, uuid} <- Validators.cast_uuid(entry_id) do
      query =
        from(r in LexicalRelation,
          join: s in Entry,
          on: s.id == r.source_entry_id,
          join: t in Entry,
          on: t.id == r.target_entry_id,
          where:
            r.review_status == "approved" and
              (r.source_entry_id == ^uuid or
                 (r.is_symmetric and r.target_entry_id == ^uuid)),
          where:
            s.status == "published" and is_nil(s.deleted_at) and
              t.status == "published" and is_nil(t.deleted_at),
          preload: [target_entry: :lemmas, source_entry: :lemmas]
        )

      query = if type, do: where(query, [r], r.relation_type == ^type), else: query
      Repo.all(query)
    else
      :error -> []
    end
  end

  ## Written forms

  def add_written_form(lemma_id, attrs) do
    attrs =
      attrs
      |> Support.stringify_keys()
      |> Map.put("lemma_id", lemma_id)
      |> Map.put("review_status", "pending")

    Support.transact(fn ->
      with {:ok, _lemma} <- Support.fetch_record(Lemma, lemma_id),
           {:ok, form} <- %WrittenForm{} |> WrittenForm.changeset(attrs) |> Repo.insert() do
        {:ok, form}
      end
    end)
  end

  def approve_written_form(id, opts \\ []) do
    approve_lemma_child(WrittenForm, "written_form", id, Keyword.put(opts, :reindex?, true))
  end

  def delete_written_form(id, opts \\ []) do
    expected_entry_id = Keyword.get(opts, :entry_id)

    Support.transact(fn ->
      with {:ok, form} <- lock_record(WrittenForm, id),
           {:ok, lemma} <- Support.fetch_record(Lemma, form.lemma_id),
           :ok <- Support.verify_entry_ownership(lemma.entry_id, expected_entry_id),
           {:ok, deleted} <- Repo.delete(form),
           {:ok, _job} <- Indexer.enqueue_entry(lemma.entry_id) do
        {:ok, deleted}
      end
    end)
  end

  ## Morphological forms

  def add_morphological_form(lemma_id, attrs) do
    attrs =
      attrs
      |> Support.stringify_keys()
      |> Map.put("lemma_id", lemma_id)
      |> Map.put("review_status", "pending")
      |> Support.blank_to_nil(["grammatical_tag_id", "source_id"])

    Support.transact(fn ->
      with {:ok, lemma} <- Support.fetch_record(Lemma, lemma_id),
           {:ok, form} <-
             %MorphologicalForm{} |> MorphologicalForm.changeset(attrs) |> Repo.insert(),
           {:ok, _job} <- Indexer.enqueue_entry(lemma.entry_id) do
        {:ok, form}
      end
    end)
  end

  def approve_morphological_form(id, opts \\ []) do
    approve_lemma_child(
      MorphologicalForm,
      "morphological_form",
      id,
      Keyword.put(opts, :reindex?, true)
    )
  end

  def delete_morphological_form(id, opts \\ []) do
    expected_entry_id = Keyword.get(opts, :entry_id)

    Support.transact(fn ->
      with {:ok, form} <- lock_record(MorphologicalForm, id),
           {:ok, lemma} <- Support.fetch_record(Lemma, form.lemma_id),
           :ok <- Support.verify_entry_ownership(lemma.entry_id, expected_entry_id),
           {:ok, deleted} <- Repo.delete(form),
           {:ok, _job} <- Indexer.enqueue_entry(lemma.entry_id) do
        {:ok, deleted}
      end
    end)
  end

  ## Pronunciations

  def add_pronunciation(lemma_id, attrs) do
    attrs =
      attrs
      |> Support.stringify_keys()
      |> Map.put("lemma_id", lemma_id)
      |> Map.put("review_status", "pending")
      |> Support.blank_to_nil(["notation", "ipa", "audio_url", "notes"])

    %Pronunciation{}
    |> Pronunciation.changeset(attrs)
    |> Repo.insert()
  end

  def approve_pronunciation(id, opts \\ []) do
    approve_lemma_child(Pronunciation, "pronunciation", id, opts)
  end

  def delete_pronunciation(id, opts \\ []) do
    expected_entry_id = Keyword.get(opts, :entry_id)

    with {:ok, pron} <- Support.fetch_record(Pronunciation, id),
         {:ok, lemma} <- Support.fetch_record(Lemma, pron.lemma_id),
         :ok <- Support.verify_entry_ownership(lemma.entry_id, expected_entry_id) do
      Repo.delete(pron)
    end
  end

  ## Examples, etymologies & relations

  def add_example(entry_id, attrs) do
    attrs =
      attrs
      |> Support.stringify_keys()
      |> Map.put("entry_id", entry_id)
      |> Map.put("review_status", "pending")
      |> Map.put_new("language_code", "mn")
      |> Support.blank_to_nil(["source_id", "definition_id"])
      |> then(fn m ->
        if is_nil(Map.get(m, "source_id")) and is_nil(Map.get(m, "usage_context")) do
          Map.put(m, "usage_context", "authored")
        else
          m
        end
      end)

    with :ok <- check_definition_belongs_to_entry(entry_id, Map.get(attrs, "definition_id")) do
      %Example{}
      |> Example.changeset(attrs)
      |> Repo.insert()
    end
  end

  def approve_example(id, opts \\ []), do: approve_entry_child(Example, "example", id, opts)
  def delete_example(id, opts \\ []), do: delete_entry_child(Example, id, opts)

  def add_etymology(entry_id, attrs) do
    attrs =
      attrs
      |> Support.stringify_keys()
      |> Map.put("entry_id", entry_id)
      |> Map.put("review_status", "pending")
      |> Map.put_new("language_code", "mn")
      |> Support.blank_to_nil(["source_id", "origin_language_code", "origin_text"])

    %Etymology{}
    |> Etymology.changeset(attrs)
    |> Repo.insert()
  end

  def approve_etymology(id, opts \\ []), do: approve_entry_child(Etymology, "etymology", id, opts)
  def delete_etymology(id, opts \\ []), do: delete_entry_child(Etymology, id, opts)

  def add_relation(source_entry_id, attrs) do
    attrs =
      attrs
      |> Support.stringify_keys()
      |> Map.put("source_entry_id", source_entry_id)
      |> Map.put("review_status", "pending")
      |> Support.blank_to_nil(["source_id", "target_entry_id"])
      |> maybe_default_symmetric()

    %LexicalRelation{}
    |> LexicalRelation.changeset(attrs)
    |> Repo.insert()
  end

  def approve_relation(id, opts \\ []) do
    expected_entry_id = Keyword.get(opts, :entry_id)

    Support.transact(fn ->
      with {:ok, relation} <- lock_record(LexicalRelation, id),
           :ok <- Support.verify_relation_ownership(relation, expected_entry_id) do
        finalize_child_approval(relation, "lexical_relation", relation.source_entry_id, opts)
      end
    end)
  end

  def delete_relation(id, opts \\ []) do
    expected_entry_id = Keyword.get(opts, :entry_id)

    with {:ok, relation} <- Support.fetch_record(LexicalRelation, id),
         :ok <- Support.verify_relation_ownership(relation, expected_entry_id) do
      Repo.delete(relation)
    end
  end

  ## Private helpers

  defp approve_lemma_child(schema, resource_type, id, opts) do
    expected_entry_id = Keyword.get(opts, :entry_id)
    reindex? = Keyword.get(opts, :reindex?, false)

    Support.transact(fn ->
      with {:ok, record} <- lock_record(schema, id),
           {:ok, lemma} <- Support.fetch_record(Lemma, record.lemma_id),
           :ok <- Support.verify_entry_ownership(lemma.entry_id, expected_entry_id),
           {:ok, updated} <-
             finalize_child_approval(record, resource_type, lemma.entry_id, opts),
           {:ok, _job} <- maybe_enqueue_index(lemma.entry_id, reindex?) do
        {:ok, updated}
      end
    end)
  end

  defp approve_entry_child(schema, resource_type, id, opts) do
    expected_entry_id = Keyword.get(opts, :entry_id)

    Support.transact(fn ->
      with {:ok, record} <- lock_record(schema, id),
           :ok <- Support.verify_entry_ownership(record.entry_id, expected_entry_id) do
        finalize_child_approval(record, resource_type, record.entry_id, opts)
      end
    end)
  end

  # Only pending child records may transition to approved; writes audit log atomically.
  defp finalize_child_approval(
         %{review_status: "pending"} = record,
         resource_type,
         entry_id,
         opts
       ) do
    actor_id = Validators.normalize_uuid(Keyword.get(opts, :actor_id))
    comment = clean_comment(Keyword.get(opts, :comment))

    metadata =
      %{entry_id: entry_id}
      |> then(&if(comment, do: Map.put(&1, :comment, comment), else: &1))

    with {:ok, updated} <-
           record
           |> Ecto.Changeset.change(review_status: "approved")
           |> Repo.update(),
         {:ok, _audit} <-
           Audit.log("#{resource_type}.approved",
             actor_id: actor_id,
             resource_type: resource_type,
             resource_id: updated.id,
             metadata: metadata
           ) do
      {:ok, updated}
    end
  end

  defp finalize_child_approval(_record, _resource_type, _entry_id, _opts) do
    {:error, :invalid_status}
  end

  defp maybe_enqueue_index(entry_id, true), do: Indexer.enqueue_entry(entry_id)
  defp maybe_enqueue_index(_entry_id, false), do: {:ok, nil}

  defp lock_record(schema, id) do
    with {:ok, uuid} <- Validators.cast_uuid(id),
         record when not is_nil(record) <-
           from(r in schema, where: r.id == ^uuid, lock: "FOR UPDATE") |> Repo.one() do
      {:ok, record}
    else
      _ -> {:error, :not_found}
    end
  end

  defp delete_entry_child(schema, id, opts) do
    expected_entry_id = Keyword.get(opts, :entry_id)

    with {:ok, record} <- Support.fetch_record(schema, id),
         :ok <- Support.verify_entry_ownership(record.entry_id, expected_entry_id) do
      Repo.delete(record)
    end
  end

  defp check_definition_belongs_to_entry(_entry_id, nil), do: :ok

  defp check_definition_belongs_to_entry(entry_id, definition_id) do
    with {:ok, uuid} <- Validators.cast_uuid(definition_id),
         %Definition{entry_id: ^entry_id} <- Repo.get(Definition, uuid) do
      :ok
    else
      _ -> {:error, :invalid_definition}
    end
  end

  defp maybe_default_symmetric(attrs) do
    type = Map.get(attrs, "relation_type")

    if type in ["synonym", "antonym"] and is_nil(Map.get(attrs, "is_symmetric")) do
      Map.put(attrs, "is_symmetric", true)
    else
      attrs
    end
  end

  defp clean_comment(text) when is_binary(text) do
    case String.trim(text) do
      "" -> nil
      trimmed -> trimmed
    end
  end

  defp clean_comment(_), do: nil
end
