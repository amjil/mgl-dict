defmodule Mdictionary.Lexicon.WrittenForm do
  use Ecto.Schema
  import Ecto.Changeset

  alias Mdictionary.MongolianText

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id

  @form_types ~w(variant historical orthographic other)

  schema "written_forms" do
    field :form_text, :string
    field :normalized_text, :string
    field :search_key, :string
    field :form_type, :string, default: "variant"
    field :is_preferred, :boolean, default: false

    belongs_to :lemma, Mdictionary.Lexicon.Lemma

    timestamps(type: :utc_datetime_usec, updated_at: false)
  end

  def changeset(form, attrs) do
    form
    |> cast(attrs, [:lemma_id, :form_text, :form_type, :is_preferred])
    |> validate_required([:lemma_id, :form_text, :form_type])
    |> validate_inclusion(:form_type, @form_types)
    |> put_text_fields()
    |> foreign_key_constraint(:lemma_id)
  end

  defp put_text_fields(changeset) do
    case get_change(changeset, :form_text) || get_field(changeset, :form_text) do
      text when is_binary(text) ->
        changeset
        |> put_change(:normalized_text, MongolianText.normalize_unicode(text))
        |> put_change(:search_key, MongolianText.to_search_key(text))

      _ ->
        changeset
    end
  end
end
