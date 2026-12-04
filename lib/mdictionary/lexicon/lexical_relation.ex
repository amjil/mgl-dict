defmodule Mdictionary.Lexicon.LexicalRelation do
  use Ecto.Schema
  import Ecto.Changeset

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id

  @relation_types ~w(synonym antonym derived related compound variant)
  @review_statuses ~w(pending approved rejected)

  schema "lexical_relations" do
    field :relation_type, :string
    field :is_symmetric, :boolean, default: false
    field :review_status, :string, default: "pending"

    belongs_to :source_entry, Mdictionary.Lexicon.Entry
    belongs_to :target_entry, Mdictionary.Lexicon.Entry
    belongs_to :source, Mdictionary.Sources.LexiconSource

    timestamps(type: :utc_datetime_usec, updated_at: false)
  end

  def relation_types, do: @relation_types

  def changeset(relation, attrs) do
    relation
    |> cast(attrs, [
      :source_entry_id,
      :target_entry_id,
      :relation_type,
      :is_symmetric,
      :source_id,
      :review_status
    ])
    |> validate_required([:source_entry_id, :target_entry_id, :relation_type, :review_status])
    |> validate_inclusion(:relation_type, @relation_types)
    |> validate_inclusion(:review_status, @review_statuses)
    |> validate_not_self_relation()
    |> foreign_key_constraint(:source_entry_id)
    |> foreign_key_constraint(:target_entry_id)
    |> foreign_key_constraint(:source_id)
  end

  defp validate_not_self_relation(changeset) do
    source_id = get_field(changeset, :source_entry_id)
    target_id = get_field(changeset, :target_entry_id)

    if is_binary(source_id) and source_id == target_id do
      add_error(changeset, :target_entry_id, "cannot relate an entry to itself")
    else
      changeset
    end
  end
end
