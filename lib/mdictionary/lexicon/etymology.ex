defmodule Mdictionary.Lexicon.Etymology do
  use Ecto.Schema
  import Ecto.Changeset

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id

  @review_statuses ~w(pending approved rejected)

  schema "etymologies" do
    field :etymology_text, :string
    field :language_code, :string, default: "mn"
    # Structured origin: the language the word was borrowed/derived from and
    # the original word in that language.
    field :origin_language_code, :string
    field :origin_text, :string
    field :review_status, :string, default: "pending"

    belongs_to :entry, Mdictionary.Lexicon.Entry
    belongs_to :source, Mdictionary.Sources.LexiconSource

    timestamps(type: :utc_datetime_usec, updated_at: false)
  end

  def changeset(etymology, attrs) do
    etymology
    |> cast(attrs, [
      :entry_id,
      :etymology_text,
      :language_code,
      :origin_language_code,
      :origin_text,
      :source_id,
      :review_status
    ])
    |> validate_required([:entry_id, :etymology_text, :language_code, :review_status])
    |> validate_inclusion(:review_status, @review_statuses)
    |> foreign_key_constraint(:entry_id)
    |> foreign_key_constraint(:source_id)
  end
end
