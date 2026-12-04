defmodule Mdictionary.Audit.AuditLog do
  use Ecto.Schema
  import Ecto.Changeset

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id

  schema "audit_logs" do
    field :actor_id, :binary_id
    field :actor_type, :string, default: "user"
    field :action, :string
    field :resource_type, :string
    field :resource_id, :binary_id
    field :metadata, :map, default: %{}

    timestamps(type: :utc_datetime_usec, updated_at: false)
  end

  def changeset(log, attrs) do
    log
    |> cast(attrs, [:actor_id, :actor_type, :action, :resource_type, :resource_id, :metadata])
    |> validate_required([:action, :actor_type])
  end
end
