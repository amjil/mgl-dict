defmodule Mdictionary.Lexicon.Definition do
  use Ecto.Schema
  import Ecto.Changeset

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id

  @statuses ~w(draft pending_review published rejected)

  schema "definitions" do
    field :definition_text, :string
    field :definition_language_code, :string, default: "mn"
    field :definition_type, :string, default: "general"
    field :sense_number, :integer, default: 1
    field :usage_note, :string
    field :status, :string, default: "draft"

    belongs_to :entry, Mdictionary.Lexicon.Entry
    belongs_to :part_of_speech, Mdictionary.Lexicon.PartOfSpeech
    belongs_to :source, Mdictionary.Sources.LexiconSource

    timestamps(type: :utc_datetime_usec)
  end

  def changeset(definition, attrs) do
    definition
    |> cast(attrs, [
      :entry_id,
      :part_of_speech_id,
      :definition_text,
      :definition_language_code,
      :definition_type,
      :sense_number,
      :usage_note,
      :source_id,
      :status
    ])
    |> validate_required([:entry_id, :definition_text, :definition_language_code, :status])
    |> validate_inclusion(:status, @statuses)
    |> validate_number(:sense_number, greater_than: 0)
    |> unique_constraint([:entry_id, :sense_number])
    |> foreign_key_constraint(:entry_id)
    |> foreign_key_constraint(:part_of_speech_id)
    |> foreign_key_constraint(:source_id)
  end
end
