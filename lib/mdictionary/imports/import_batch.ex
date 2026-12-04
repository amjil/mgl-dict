defmodule Mdictionary.Imports.ImportBatch do
  use Ecto.Schema
  import Ecto.Changeset

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id

  @formats ~w(csv json jsonl)
  @statuses ~w(pending validating preview_ready importing completed failed cancelled)

  schema "import_batches" do
    field :name, :string
    field :format, :string
    field :status, :string, default: "pending"
    field :file_path, :string
    field :stats, :map, default: %{}
    field :created_by, :binary_id

    belongs_to :source, Mdictionary.Sources.LexiconSource
    has_many :records, Mdictionary.Imports.ImportRecord, foreign_key: :batch_id

    timestamps(type: :utc_datetime_usec)
  end

  def formats, do: @formats
  def statuses, do: @statuses

  def changeset(batch, attrs) do
    batch
    |> cast(attrs, [:name, :format, :source_id, :status, :file_path, :stats, :created_by])
    |> validate_required([:name, :format, :source_id, :status])
    |> validate_inclusion(:format, @formats)
    |> validate_inclusion(:status, @statuses)
    |> foreign_key_constraint(:source_id)
  end
end
