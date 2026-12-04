defmodule Mdictionary.Accounts.ServiceClient do
  use Ecto.Schema
  import Ecto.Changeset

  alias Mdictionary.Accounts.AuthAdapter

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id

  schema "service_clients" do
    field :name, :string
    field :client_key, :string
    field :secret_hash, :string
    field :scopes, {:array, :string}, default: []
    field :active, :boolean, default: true
    field :revoked_at, :utc_datetime_usec

    timestamps(type: :utc_datetime_usec)
  end

  def changeset(client, attrs) do
    client
    |> cast(attrs, [:name, :client_key, :secret_hash, :scopes, :active, :revoked_at])
    |> validate_required([:name, :client_key, :secret_hash])
    |> validate_format(:client_key, ~r/\A[A-Za-z0-9_-]+\z/,
      message: "must contain only letters, digits, underscores, or hyphens"
    )
    |> update_change(:scopes, &AuthAdapter.normalize_scopes/1)
    |> unique_constraint(:client_key)
  end
end
