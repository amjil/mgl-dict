defmodule Mdictionary.Lexicon.SearchDocument do
  use Ecto.Schema
  import Ecto.Changeset

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id

  @match_kinds ~w(lemma variant morphology)

  schema "search_documents" do
    field :lemma_text, :string
    field :form_text, :string
    field :search_key, :string
    field :normalized_text, :string
    field :match_kind, :string, default: "lemma"
    field :script_code, :string
    field :is_verified, :boolean, default: false
    field :part_of_speech, :string
    field :short_definition, :string
    field :payload, :map, default: %{}

    belongs_to :entry, Mdictionary.Lexicon.Entry

    timestamps(type: :utc_datetime_usec)
  end

  def changeset(doc, attrs) do
    doc
    |> cast(attrs, [
      :entry_id,
      :lemma_text,
      :form_text,
      :search_key,
      :normalized_text,
      :match_kind,
      :script_code,
      :is_verified,
      :part_of_speech,
      :short_definition,
      :payload
    ])
    |> validate_required([:entry_id, :search_key, :normalized_text, :match_kind])
    |> validate_inclusion(:match_kind, @match_kinds)
  end
end
