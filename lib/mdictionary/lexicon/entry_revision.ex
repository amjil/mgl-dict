defmodule Mdictionary.Lexicon.EntryRevision do
  use Ecto.Schema
  import Ecto.Changeset

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id

  schema "entry_revisions" do
    field :revision_number, :integer
    field :snapshot, :map, default: %{}
    field :change_summary, :string
    field :changed_by, :binary_id

    belongs_to :entry, Mdictionary.Lexicon.Entry

    timestamps(type: :utc_datetime_usec, updated_at: false)
  end

  def changeset(revision, attrs) do
    revision
    |> cast(attrs, [:entry_id, :revision_number, :snapshot, :change_summary, :changed_by])
    |> validate_required([:entry_id, :revision_number, :snapshot])
    |> unique_constraint([:entry_id, :revision_number])
  end
end
