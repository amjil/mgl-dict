defmodule Mdictionary.Accounts.AdminIdentity do
  use Ecto.Schema
  import Ecto.Changeset

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id

  schema "admin_identities" do
    field :issuer, :string
    field :subject, :string
    field :username, :string
    field :display_name, :string
    field :last_login_at, :utc_datetime_usec

    timestamps(type: :utc_datetime_usec)
  end

  def changeset(identity, attrs) do
    identity
    |> cast(attrs, [:issuer, :subject, :username, :display_name, :last_login_at])
    |> validate_required([:issuer, :subject])
    |> unique_constraint([:issuer, :subject], name: :admin_identities_issuer_subject_idx)
  end
end
