defmodule Mdictionary.Lexicon.Pronunciation do
  use Ecto.Schema
  import Ecto.Changeset

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id

  @review_statuses ~w(pending approved rejected)

  schema "pronunciations" do
    field :notation, :string
    field :ipa, :string
    field :audio_url, :string
    field :notes, :string
    field :review_status, :string, default: "pending"

    belongs_to :lemma, Mdictionary.Lexicon.Lemma

    timestamps(type: :utc_datetime_usec, updated_at: false)
  end

  def changeset(pronunciation, attrs) do
    pronunciation
    |> cast(attrs, [:lemma_id, :notation, :ipa, :audio_url, :notes, :review_status])
    |> validate_required([:lemma_id, :review_status])
    |> validate_inclusion(:review_status, @review_statuses)
    |> validate_sound_present()
    |> Mdictionary.Validators.validate_http_url(:audio_url)
    |> foreign_key_constraint(:lemma_id)
  end

  # A pronunciation record must carry at least one actual pronunciation datum.
  defp validate_sound_present(changeset) do
    if Enum.any?([:notation, :ipa, :audio_url], &present?(get_field(changeset, &1))) do
      changeset
    else
      add_error(changeset, :notation, "at least one of notation, ipa or audio_url is required")
    end
  end

  defp present?(value), do: is_binary(value) and String.trim(value) != ""
end
