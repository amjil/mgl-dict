defmodule Mdictionary.Lexicon.EntrySource do
  use Ecto.Schema
  import Ecto.Changeset

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id

  schema "entry_sources" do
    field :source_reference, :string
    field :source_definition, :string
    field :confidence, :decimal

    belongs_to :entry, Mdictionary.Lexicon.Entry
    belongs_to :source, Mdictionary.Sources.LexiconSource

    timestamps(type: :utc_datetime_usec, updated_at: false)
  end

  def changeset(entry_source, attrs) do
    entry_source
    |> cast(attrs, [
      :entry_id,
      :source_id,
      :source_reference,
      :source_definition,
      :confidence
    ])
    |> validate_required([:entry_id, :source_id])
    |> unique_constraint([:entry_id, :source_id])
    |> foreign_key_constraint(:entry_id)
    |> foreign_key_constraint(:source_id)
  end
end
