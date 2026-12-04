defmodule Mdictionary.Lexicon.Lemma do
  use Ecto.Schema
  import Ecto.Changeset

  alias Mdictionary.MongolianText

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id

  schema "lemmas" do
    field :language_code, :string, default: "mn"
    field :script_code, :string, default: "Mong"
    field :lemma_text, :string
    field :normalized_text, :string
    field :search_key, :string
    field :is_primary, :boolean, default: false

    belongs_to :entry, Mdictionary.Lexicon.Entry
    has_many :written_forms, Mdictionary.Lexicon.WrittenForm
    has_many :pronunciations, Mdictionary.Lexicon.Pronunciation
    has_many :morphological_forms, Mdictionary.Lexicon.MorphologicalForm

    timestamps(type: :utc_datetime_usec, updated_at: false)
  end

  def changeset(lemma, attrs) do
    lemma
    |> cast(attrs, [
      :entry_id,
      :language_code,
      :script_code,
      :lemma_text,
      :is_primary
    ])
    |> validate_required([:entry_id, :language_code, :script_code, :lemma_text])
    |> MongolianText.validate_text_field(:lemma_text)
    |> put_text_fields()
    |> unique_constraint([:entry_id, :language_code, :script_code, :lemma_text],
      name: :lemmas_entry_lang_script_text_index
    )
    |> unique_constraint(:is_primary,
      name: :lemmas_one_primary_per_language_script,
      message: "already has a primary lemma for this language and script"
    )
  end

  defp put_text_fields(changeset) do
    case get_change(changeset, :lemma_text) || get_field(changeset, :lemma_text) do
      text when is_binary(text) ->
        changeset
        |> put_change(:normalized_text, MongolianText.normalize_unicode(text))
        |> put_change(:search_key, MongolianText.to_search_key(text))

      _ ->
        changeset
    end
  end
end
