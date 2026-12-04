defmodule Mdictionary.Lexicon.Workflow do
  @moduledoc false

  import Ecto.Query

  alias Ecto.Multi
  alias Mdictionary.Audit

  alias Mdictionary.Lexicon.{
    Definition,
    Entries,
    Entry,
    EntryRevision,
    Etymology,
    Example,
    Lemma,
    LexicalRelation,
    Pronunciation,
    ReviewTask,
    Support,
    WrittenForm
  }

  alias Mdictionary.Quality
  alias Mdictionary.Repo
  alias Mdictionary.Search.Indexer
  alias Mdictionary.Validators

  def submit_for_review(%Entry{} = entry, opts \\ []) do
    actor_id = Validators.normalize_uuid(Keyword.get(opts, :actor_id))

    Multi.new()
    |> Multi.run(:locked_entry, fn repo, _ ->
      with {:ok, locked} <- Support.lock_entry(repo, entry.id) do
        if locked.status in ["draft", "rejected"] do
          {:ok, locked}
        else
          {:error, :invalid_status}
        end
      end
    end)
    |> Multi.run(:entry, fn repo, %{locked_entry: locked} ->
      locked
      |> Entry.transition_changeset(%{status: "pending_review", updated_by: actor_id})
      |> repo.update()
    end)
    |> Multi.run(:revision, fn repo, %{entry: updated} ->
      Support.create_revision(repo, updated, "submit", actor_id)
    end)
    |> Multi.run(:review_task, fn repo, %{entry: updated, revision: revision} ->
      %ReviewTask{}
      |> ReviewTask.changeset(%{
        entry_id: updated.id,
        revision_id: revision.id,
        status: "pending"
      })
      |> repo.insert()
    end)
    |> Repo.transaction()
    |> case do
      {:ok, %{entry: updated}} -> {:ok, Entries.get_entry!(updated.id)}
      {:error, _step, reason, _} -> {:error, reason}
    end
  end

  def approve_entry(%Entry{} = entry, opts \\ []) do
    actor_id = Validators.normalize_uuid(Keyword.get(opts, :actor_id))
    comment = Keyword.get(opts, :comment)
    now = DateTime.utc_now() |> DateTime.truncate(:microsecond)

    Multi.new()
    |> Multi.run(:locked_entry, fn repo, _ ->
      with {:ok, locked} <- Support.lock_entry(repo, entry.id) do
        if locked.status == "pending_review" do
          {:ok, locked}
        else
          {:error, :invalid_status}
        end
      end
    end)
    |> Multi.run(:quality, fn _repo, %{locked_entry: locked} ->
      case Quality.check_entry_for_publish(locked) do
        :ok -> {:ok, :ok}
        {:error, issues} -> {:error, {:quality_failed, issues}}
      end
    end)
    |> Multi.run(:entry, fn repo, %{locked_entry: locked} ->
      locked
      |> Entry.transition_changeset(%{
        status: "published",
        published_at: now,
        is_verified: true,
        updated_by: actor_id
      })
      |> repo.update()
    end)
    |> Multi.run(:definitions, fn repo, %{entry: updated} ->
      {count, _} =
        from(d in Definition, where: d.entry_id == ^updated.id)
        |> repo.update_all(set: [status: "published", updated_at: now])

      {:ok, count}
    end)
    |> Multi.run(:children, fn repo, %{entry: updated} ->
      approve_pending_children(repo, updated.id)
    end)
    |> Multi.run(:review_tasks, fn repo, %{entry: updated} ->
      close_pending_reviews(repo, updated.id, "approved", actor_id, comment)
    end)
    |> Multi.run(:revision, fn repo, %{entry: updated} ->
      Support.create_revision(repo, updated, "approve", actor_id)
    end)
    |> Multi.run(:audit, fn _repo, %{entry: updated} ->
      Audit.log("entry.approved",
        actor_id: actor_id,
        resource_type: "lexicon_entry",
        resource_id: updated.id,
        metadata: %{comment: comment}
      )
    end)
    |> Indexer.enqueue_entry_multi(:index_job, fn %{entry: updated} -> updated.id end)
    |> Repo.transaction()
    |> case do
      {:ok, %{entry: updated}} -> {:ok, Entries.get_entry!(updated.id)}
      {:error, _step, reason, _} -> {:error, reason}
    end
  end

  def reject_entry(%Entry{} = entry, opts \\ []) do
    actor_id = Validators.normalize_uuid(Keyword.get(opts, :actor_id))
    comment = Keyword.get(opts, :comment)

    Multi.new()
    |> Multi.run(:locked_entry, fn repo, _ ->
      with {:ok, locked} <- Support.lock_entry(repo, entry.id) do
        if locked.status == "pending_review" do
          {:ok, locked}
        else
          {:error, :invalid_status}
        end
      end
    end)
    |> Multi.run(:entry, fn repo, %{locked_entry: locked} ->
      locked
      |> Entry.transition_changeset(%{status: "rejected", updated_by: actor_id})
      |> repo.update()
    end)
    |> Multi.run(:review_tasks, fn repo, %{entry: updated} ->
      close_pending_reviews(repo, updated.id, "rejected", actor_id, comment)
    end)
    |> Multi.run(:revision, fn repo, %{entry: updated} ->
      Support.create_revision(repo, updated, "reject", actor_id)
    end)
    |> Multi.run(:audit, fn _repo, %{entry: updated} ->
      Audit.log("entry.rejected",
        actor_id: actor_id,
        resource_type: "lexicon_entry",
        resource_id: updated.id,
        metadata: %{comment: comment}
      )
    end)
    |> Repo.transaction()
    |> case do
      {:ok, %{entry: updated}} -> {:ok, Entries.get_entry!(updated.id)}
      {:error, _step, reason, _} -> {:error, reason}
    end
  end

  def list_review_tasks(opts \\ []) do
    status = Keyword.get(opts, :status, "pending")
    limit = opts |> Keyword.get(:limit, 100) |> min(500) |> max(1)

    ReviewTask
    |> where([t], t.status == ^status)
    |> order_by([t], desc: t.inserted_at)
    |> limit(^limit)
    |> preload(entry: [:lemmas, definitions: :part_of_speech])
    |> Repo.all()
  end

  @doc """
  Paginate review tasks with full entry associations preloaded for the Review workbench
  (including everything required by `Quality.check_entry_for_publish/1` to avoid N+1).
  """
  def list_review_tasks_paginated(opts \\ []) do
    status = Keyword.get(opts, :status, "pending")
    status = if status in ReviewTask.statuses(), do: status, else: "pending"
    page = max(Keyword.get(opts, :page, 1), 1)
    per_page = opts |> Keyword.get(:per_page, 20) |> min(100) |> max(1)
    offset = (page - 1) * per_page

    base =
      from(t in ReviewTask,
        join: e in Entry,
        on: e.id == t.entry_id,
        where: t.status == ^status and is_nil(e.deleted_at)
      )

    total = Repo.aggregate(base, :count)

    rows =
      base
      |> order_by([t], desc: t.inserted_at, asc: t.id)
      |> limit(^(per_page + 1))
      |> offset(^offset)
      |> preload(
        entry: [
          :examples,
          definitions: :part_of_speech,
          entry_sources: :source,
          lemmas: [:morphological_forms]
        ]
      )
      |> Repo.all()

    has_more = length(rows) > per_page
    tasks = Enum.take(rows, per_page)

    %{
      tasks: tasks,
      meta: %{
        page: page,
        per_page: per_page,
        total: total,
        total_pages: max(ceil(total / per_page), 1),
        has_more: has_more
      }
    }
  end

  def list_revisions(entry_id, opts \\ []) do
    limit = opts |> Keyword.get(:limit, 100) |> min(500) |> max(1)

    with {:ok, uuid} <- Validators.cast_uuid(entry_id) do
      EntryRevision
      |> where([r], r.entry_id == ^uuid)
      |> order_by([r], desc: r.revision_number)
      |> limit(^limit)
      |> Repo.all()
    else
      :error -> []
    end
  end

  # Entry-level approval covers the entry's own examples, etymologies, outgoing
  # relations and pronunciations. Morphological forms keep individual approval.
  defp approve_pending_children(repo, entry_id) do
    approve = [review_status: "approved"]

    {examples, _} =
      from(x in Example, where: x.entry_id == ^entry_id and x.review_status == "pending")
      |> repo.update_all(set: approve)

    {etymologies, _} =
      from(x in Etymology, where: x.entry_id == ^entry_id and x.review_status == "pending")
      |> repo.update_all(set: approve)

    {relations, _} =
      from(r in LexicalRelation,
        where: r.source_entry_id == ^entry_id and r.review_status == "pending"
      )
      |> repo.update_all(set: approve)

    lemma_ids = repo.all(from(l in Lemma, where: l.entry_id == ^entry_id, select: l.id))

    {pronunciations, _} =
      from(p in Pronunciation, where: p.lemma_id in ^lemma_ids and p.review_status == "pending")
      |> repo.update_all(set: approve)

    {written_forms, _} =
      from(w in WrittenForm, where: w.lemma_id in ^lemma_ids and w.review_status == "pending")
      |> repo.update_all(set: approve)

    {:ok,
     %{
       examples: examples,
       etymologies: etymologies,
       relations: relations,
       pronunciations: pronunciations,
       written_forms: written_forms
     }}
  end

  defp close_pending_reviews(repo, entry_id, status, actor_id, comment) do
    now = DateTime.utc_now() |> DateTime.truncate(:microsecond)

    {count, _} =
      from(t in ReviewTask, where: t.entry_id == ^entry_id and t.status == "pending")
      |> repo.update_all(
        set: [
          status: status,
          reviewed_by: actor_id,
          review_comment: comment,
          reviewed_at: now
        ]
      )

    {:ok, count}
  end
end
