defmodule Mdictionary.Lexicon.GrammaticalTag do
  use Ecto.Schema
  import Ecto.Changeset

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id

  schema "grammatical_tags" do
    field :code, :string
    field :label_mn, :string
    field :label_en, :string
    field :description, :string

    timestamps(type: :utc_datetime_usec, updated_at: false)
  end

  def changeset(tag, attrs) do
    tag
    |> cast(attrs, [:code, :label_mn, :label_en, :description])
    |> validate_required([:code])
    |> unique_constraint(:code)
  end
end
