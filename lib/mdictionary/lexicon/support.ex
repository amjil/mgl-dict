defmodule Mdictionary.Lexicon.Support do
  @moduledoc false

  import Ecto.Query

  alias Mdictionary.Lexicon.{
    Entry,
    EntryRevision,
    EntrySource,
    GrammaticalTag,
    LexicalRelation,
    PartOfSpeech,
    ReviewTask,
    SearchDocument
  }

  alias Mdictionary.Repo
  alias Mdictionary.Search.Indexer
  alias Mdictionary.Validators

  ## Parts of speech & grammatical tags

  def list_parts_of_speech do
    PartOfSpeech |> order_by([p], asc: p.code) |> Repo.all()
  end

  def get_part_of_speech_by_code(code) do
    Repo.get_by(PartOfSpeech, code: code)
  end

  def ensure_part_of_speech!(code, attrs \\ %{}) do
    case get_part_of_speech_by_code(code) do
      %PartOfSpeech{} = pos ->
        pos

      nil ->
        attrs = attrs |> stringify_keys() |> Map.put("code", code)
        changeset = PartOfSpeech.changeset(%PartOfSpeech{}, attrs)

        # Avoid raising unique violations inside caller transactions.
        case Repo.insert(changeset, on_conflict: :nothing, conflict_target: :code) do
          {:ok, _} ->
            Repo.get_by!(PartOfSpeech, code: code)

          {:error, changeset} ->
            raise Ecto.InvalidChangesetError, action: :insert, changeset: changeset
        end
    end
  end

  def list_grammatical_tags do
    GrammaticalTag |> order_by([g], asc: g.code) |> Repo.all()
  end

  def ensure_grammatical_tag!(code, attrs \\ %{}) do
    case Repo.get_by(GrammaticalTag, code: code) do
      %GrammaticalTag{} = tag ->
        tag

      nil ->
        attrs = attrs |> stringify_keys() |> Map.put("code", code)
        changeset = GrammaticalTag.changeset(%GrammaticalTag{}, attrs)

        # Avoid raising unique violations inside caller transactions.
        case Repo.insert(changeset, on_conflict: :nothing, conflict_target: :code) do
          {:ok, _} ->
            Repo.get_by!(GrammaticalTag, code: code)

          {:error, changeset} ->
            raise Ecto.InvalidChangesetError, action: :insert, changeset: changeset
        end
    end
  end

  ## Locking, fetching, transactions & revisions

  def lock_entry(repo, entry_id) do
    with {:ok, uuid} <- Validators.cast_uuid(entry_id),
         %Entry{} = entry <-
           from(e in Entry,
             where: e.id == ^uuid and is_nil(e.deleted_at),
             lock: "FOR UPDATE"
           )
           |> repo.one() do
      {:ok, entry}
    else
      _ -> {:error, :not_found}
    end
  end

  def fetch_record(schema, id) do
    with {:ok, uuid} <- Validators.cast_uuid(id),
         record when not is_nil(record) <- Repo.get(schema, uuid) do
      {:ok, record}
    else
      _ -> {:error, :not_found}
    end
  end

  def transact(fun) do
    Repo.transaction(fn ->
      case fun.() do
        {:ok, value} -> value
        {:error, reason} -> Repo.rollback(reason)
      end
    end)
  end

  def create_revision(repo, entry, summary, actor_id) do
    next =
      from(r in EntryRevision, where: r.entry_id == ^entry.id, select: max(r.revision_number))
      |> repo.one()
      |> Kernel.||(0)
      |> Kernel.+(1)

    snapshot = entry_snapshot(repo, entry.id)

    %EntryRevision{}
    |> EntryRevision.changeset(%{
      entry_id: entry.id,
      revision_number: next,
      snapshot: snapshot,
      change_summary: summary,
      changed_by: actor_id
    })
    |> repo.insert()
  end

  def maybe_upsert_entry_source(repo, entry, attrs) do
    case blank_nil(Map.get(attrs, "source_id")) do
      nil ->
        {:ok, nil}

      source_id ->
        %EntrySource{}
        |> EntrySource.changeset(%{entry_id: entry.id, source_id: source_id})
        |> repo.insert(on_conflict: :nothing, conflict_target: [:entry_id, :source_id])
    end
  end

  # Editing published content must go through review again and drop stale search docs immediately.
  def reopen_if_published(%Entry{status: "published"} = entry, actor_id) do
    actor_uuid = Validators.normalize_uuid(actor_id)

    entry_attrs =
      if actor_uuid,
        do: %{status: "pending_review", updated_by: actor_uuid},
        else: %{status: "pending_review"}

    with {:ok, updated} <- entry |> Entry.transition_changeset(entry_attrs) |> Repo.update(),
         {:ok, revision} <- create_revision(Repo, updated, "edit_published", actor_uuid),
         {:ok, task} <-
           %ReviewTask{}
           |> ReviewTask.changeset(%{
             entry_id: updated.id,
             revision_id: revision.id,
             status: "pending"
           })
           |> Repo.insert(),
         {_deleted, _} <-
           from(sd in SearchDocument, where: sd.entry_id == ^updated.id)
           |> Repo.delete_all(),
         {:ok, _job} <- Indexer.enqueue_entry(updated.id) do
      {:ok, task}
    end
  end

  def reopen_if_published(_entry, _actor_id), do: {:ok, nil}

  ## Ownership & attribute helpers

  # Return :not_found on ownership mismatch to avoid leaking existence across entries.
  def verify_entry_ownership(_actual_entry_id, nil), do: :ok
  def verify_entry_ownership(entry_id, entry_id), do: :ok
  def verify_entry_ownership(_, _), do: {:error, :not_found}

  def verify_relation_ownership(_relation, nil), do: :ok

  def verify_relation_ownership(
        %LexicalRelation{
          source_entry_id: source_id,
          target_entry_id: target_id,
          is_symmetric: sym
        },
        expected_entry_id
      ) do
    if source_id == expected_entry_id or (sym and target_id == expected_entry_id) do
      :ok
    else
      {:error, :not_found}
    end
  end

  def stringify_keys(attrs) when is_map(attrs) do
    Map.new(attrs, fn
      {k, v} when is_atom(k) -> {Atom.to_string(k), v}
      {k, v} when is_binary(k) -> {k, v}
    end)
  end

  def blank_nil(""), do: nil
  def blank_nil(value), do: value

  def blank_to_nil(attrs, keys) do
    Enum.reduce(keys, attrs, fn key, acc ->
      case Map.get(acc, key) do
        "" -> Map.put(acc, key, nil)
        nil -> acc
        _ -> acc
      end
    end)
  end

  def maybe_put_change(changeset, _field, nil), do: changeset

  def maybe_put_change(changeset, field, value),
    do: Ecto.Changeset.put_change(changeset, field, value)

  def escape_like(text) do
    text
    |> String.replace("\\", "\\\\")
    |> String.replace("%", "\\%")
    |> String.replace("_", "\\_")
  end

  defp entry_snapshot(repo, entry_id) do
    entry =
      Entry
      |> where([e], e.id == ^entry_id)
      |> preload([:lemmas, :definitions, :entry_sources])
      |> repo.one!()

    %{
      id: entry.id,
      entry_code: entry.entry_code,
      status: entry.status,
      lemmas: Enum.map(entry.lemmas, & &1.lemma_text),
      definitions: Enum.map(entry.definitions, & &1.definition_text)
    }
  end
end
