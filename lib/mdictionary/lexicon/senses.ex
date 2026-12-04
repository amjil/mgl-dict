defmodule Mdictionary.Lexicon.Senses do
  @moduledoc false

  import Ecto.Query

  alias Mdictionary.Lexicon.{Definition, Example, Support}
  alias Mdictionary.Repo

  @definition_fields ~w(definition_text usage_note source_id part_of_speech)

  @doc """
  Adds a new sense to an entry. Sense numbers are assigned automatically.

  If the entry is already published, it goes back to `pending_review` (with a
  revision and review task), the same way any other edit to published content
  does. The new sense becomes public when the entry is approved again.
  """
  def add_definition(entry_id, attrs, opts \\ []) do
    actor_id = Keyword.get(opts, :actor_id)

    Support.transact(fn ->
      with {:ok, entry} <- Support.lock_entry(Repo, entry_id),
           def_attrs =
             attrs
             |> definition_attrs()
             |> Map.merge(%{
               "entry_id" => entry.id,
               "sense_number" => next_sense_number(entry.id),
               "status" => "draft"
             }),
           {:ok, definition} <- %Definition{} |> Definition.changeset(def_attrs) |> Repo.insert(),
           {:ok, _} <- Support.maybe_upsert_entry_source(Repo, entry, def_attrs),
           {:ok, _} <- Support.reopen_if_published(entry, actor_id) do
        {:ok, definition}
      end
    end)
  end

  @doc "Updates text, part of speech, usage note or source of one sense."
  def update_definition(id, attrs, opts \\ []) do
    actor_id = Keyword.get(opts, :actor_id)
    expected_entry_id = Keyword.get(opts, :entry_id)

    Support.transact(fn ->
      with {:ok, definition} <- Support.fetch_record(Definition, id),
           :ok <- Support.verify_entry_ownership(definition.entry_id, expected_entry_id),
           {:ok, entry} <- Support.lock_entry(Repo, definition.entry_id),
           {:ok, definition} <- Support.fetch_record(Definition, id),
           :ok <- Support.verify_entry_ownership(definition.entry_id, expected_entry_id),
           def_attrs = definition_attrs(attrs),
           {:ok, definition} <-
             definition |> Definition.changeset(def_attrs) |> Repo.update(),
           {:ok, _} <- Support.maybe_upsert_entry_source(Repo, entry, def_attrs),
           {:ok, _} <- Support.reopen_if_published(entry, actor_id) do
        {:ok, definition}
      end
    end)
  end

  @doc """
  Deletes one sense.

  Refuses to delete the last remaining sense (`:last_definition`) and senses that
  examples still point to (`:in_use`).

  Pass `entry_id:` to require the sense to belong to that entry (`:not_found` otherwise).
  """
  def delete_definition(id, opts \\ []) do
    actor_id = Keyword.get(opts, :actor_id)
    expected_entry_id = Keyword.get(opts, :entry_id)

    Support.transact(fn ->
      with {:ok, definition} <- Support.fetch_record(Definition, id),
           :ok <- Support.verify_entry_ownership(definition.entry_id, expected_entry_id),
           {:ok, entry} <- Support.lock_entry(Repo, definition.entry_id),
           {:ok, definition} <- Support.fetch_record(Definition, id),
           :ok <- Support.verify_entry_ownership(definition.entry_id, expected_entry_id),
           :ok <- ensure_not_last_definition(definition),
           :ok <- ensure_definition_unused(definition),
           {:ok, deleted} <- delete_definition_record(definition),
           {:ok, _} <- Support.reopen_if_published(entry, actor_id) do
        {:ok, deleted}
      end
    end)
  end

  defp delete_definition_record(definition) do
    changeset =
      definition
      |> Ecto.Changeset.change()
      |> Ecto.Changeset.foreign_key_constraint(:id, name: :examples_definition_id_fkey)

    case Repo.delete(changeset) do
      {:ok, deleted} -> {:ok, deleted}
      {:error, _changeset} -> {:error, :in_use}
    end
  end

  defp definition_attrs(attrs) do
    attrs
    |> Support.stringify_keys()
    |> Map.take(@definition_fields)
    |> put_part_of_speech()
    |> Support.blank_to_nil(["source_id", "usage_note"])
  end

  # Form value is a POS code (same as create_entry); absent key means "unchanged".
  defp put_part_of_speech(attrs) do
    case Map.fetch(attrs, "part_of_speech") do
      :error ->
        attrs

      {:ok, code} when code in [nil, ""] ->
        attrs |> Map.delete("part_of_speech") |> Map.put("part_of_speech_id", nil)

      {:ok, code} ->
        attrs
        |> Map.delete("part_of_speech")
        |> Map.put("part_of_speech_id", Support.ensure_part_of_speech!(code).id)
    end
  end

  defp next_sense_number(entry_id) do
    max =
      Repo.one(from(d in Definition, where: d.entry_id == ^entry_id, select: max(d.sense_number)))

    (max || 0) + 1
  end

  defp ensure_not_last_definition(%Definition{entry_id: entry_id}) do
    if Repo.aggregate(from(d in Definition, where: d.entry_id == ^entry_id), :count) > 1 do
      :ok
    else
      {:error, :last_definition}
    end
  end

  defp ensure_definition_unused(%Definition{id: id}) do
    if Repo.exists?(from(e in Example, where: e.definition_id == ^id)) do
      {:error, :in_use}
    else
      :ok
    end
  end
end
