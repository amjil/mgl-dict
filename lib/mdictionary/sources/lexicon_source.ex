defmodule Mdictionary.Sources.LexiconSource do
  use Ecto.Schema
  import Ecto.Changeset

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id

  schema "lexicon_sources" do
    field :name, :string
    field :source_type, :string
    field :author, :string
    field :publisher, :string
    field :publication_year, :integer
    field :license_code, :string
    field :license_url, :string
    field :commercial_use_allowed, :boolean, default: false
    field :modification_allowed, :boolean, default: false
    field :redistribution_allowed, :boolean, default: false
    field :attribution_required, :boolean, default: true
    field :metadata, :map, default: %{}

    timestamps(type: :utc_datetime_usec, updated_at: false)
  end

  def changeset(source, attrs) do
    source
    |> cast(attrs, [
      :name,
      :source_type,
      :author,
      :publisher,
      :publication_year,
      :license_code,
      :license_url,
      :commercial_use_allowed,
      :modification_allowed,
      :redistribution_allowed,
      :attribution_required,
      :metadata
    ])
    |> validate_required([:name, :source_type, :license_code])
    |> Mdictionary.Validators.validate_http_url(:license_url)
  end

  def publishable?(source) do
    source.license_code not in [nil, ""] and source.license_code != "unknown"
  end
end
