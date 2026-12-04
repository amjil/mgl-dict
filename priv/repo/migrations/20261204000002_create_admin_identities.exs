defmodule Mdictionary.Repo.Migrations.CreateAdminIdentities do
  use Ecto.Migration

  def change do
    create table(:admin_identities, primary_key: false) do
      add :id, :binary_id, primary_key: true
      add :issuer, :text, null: false
      add :subject, :text, null: false
      add :username, :text
      add :display_name, :text
      add :last_login_at, :utc_datetime_usec

      timestamps(type: :utc_datetime_usec)
    end

    create unique_index(:admin_identities, [:issuer, :subject],
             name: :admin_identities_issuer_subject_idx
           )
  end
end
