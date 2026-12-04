defmodule Mdictionary.Imports.ImportRecord do
  use Ecto.Schema
  import Ecto.Changeset

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id

  @statuses ~w(pending valid invalid imported skipped error)

  schema "import_records" do
    field :row_number, :integer
    field :payload, :map, default: %{}
    field :status, :string, default: "pending"
    field :error_message, :string

    belongs_to :batch, Mdictionary.Imports.ImportBatch
    belongs_to :entry, Mdictionary.Lexicon.Entry

    timestamps(type: :utc_datetime_usec, updated_at: false)
  end

  def statuses, do: @statuses

  def changeset(record, attrs) do
    record
    |> cast(attrs, [:batch_id, :row_number, :payload, :status, :error_message, :entry_id])
    |> validate_required([:batch_id, :payload, :status])
    |> validate_inclusion(:status, @statuses)
  end
end
