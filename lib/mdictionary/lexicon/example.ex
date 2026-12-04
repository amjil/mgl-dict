defmodule Mdictionary.Lexicon.Example do
  use Ecto.Schema
  import Ecto.Changeset

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id

  @review_statuses ~w(pending approved rejected)

  schema "examples" do
    field :sentence_text, :string
    field :translation_text, :string
    field :language_code, :string, default: "mn"
    field :usage_context, :string
    field :review_status, :string, default: "pending"

    belongs_to :entry, Mdictionary.Lexicon.Entry
    belongs_to :definition, Mdictionary.Lexicon.Definition
    belongs_to :source, Mdictionary.Sources.LexiconSource

    timestamps(type: :utc_datetime_usec, updated_at: false)
  end

  def changeset(example, attrs) do
    example
    |> cast(attrs, [
      :entry_id,
      :definition_id,
      :sentence_text,
      :translation_text,
      :language_code,
      :usage_context,
      :source_id,
      :review_status
    ])
    |> validate_required([:entry_id, :sentence_text, :language_code, :review_status])
    |> validate_inclusion(:review_status, @review_statuses)
    |> foreign_key_constraint(:entry_id)
    |> foreign_key_constraint(:definition_id)
    |> foreign_key_constraint(:source_id)
  end
end
