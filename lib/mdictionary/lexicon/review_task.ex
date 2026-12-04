defmodule Mdictionary.Lexicon.ReviewTask do
  use Ecto.Schema
  import Ecto.Changeset

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id

  @statuses ~w(pending approved rejected cancelled)

  schema "review_tasks" do
    field :status, :string, default: "pending"
    field :assigned_to, :binary_id
    field :reviewed_by, :binary_id
    field :review_comment, :string
    field :reviewed_at, :utc_datetime_usec

    belongs_to :entry, Mdictionary.Lexicon.Entry
    belongs_to :revision, Mdictionary.Lexicon.EntryRevision

    timestamps(type: :utc_datetime_usec, updated_at: false)
  end

  def statuses, do: @statuses

  def changeset(task, attrs) do
    task
    |> cast(attrs, [
      :entry_id,
      :revision_id,
      :status,
      :assigned_to,
      :reviewed_by,
      :review_comment,
      :reviewed_at
    ])
    |> validate_required([:entry_id, :status])
    |> validate_inclusion(:status, @statuses)
  end
end
