defmodule Mdictionary.Repo.Migrations.CreateUserAndAuthTables do
  use Ecto.Migration

  def change do
    create table(:user_favorites, primary_key: false) do
      add :user_id, :binary_id, null: false, primary_key: true

      add :entry_id, references(:lexicon_entries, type: :binary_id, on_delete: :restrict),
        null: false,
        primary_key: true

      timestamps(type: :utc_datetime_usec, updated_at: false)
    end

    create index(:user_favorites, [:user_id])
    create index(:user_favorites, [:entry_id])

    create table(:user_wordbooks, primary_key: false) do
      add :id, :binary_id, primary_key: true
      add :user_id, :binary_id, null: false
      add :name, :text, null: false
      add :description, :text

      timestamps(type: :utc_datetime_usec)
    end

    create index(:user_wordbooks, [:user_id])

    create table(:user_wordbook_entries, primary_key: false) do
      add :wordbook_id, references(:user_wordbooks, type: :binary_id, on_delete: :delete_all),
        null: false,
        primary_key: true

      add :entry_id, references(:lexicon_entries, type: :binary_id, on_delete: :restrict),
        null: false,
        primary_key: true

      add :note, :text
      add :learned_at, :utc_datetime_usec

      timestamps(type: :utc_datetime_usec, updated_at: false)
    end

    create index(:user_wordbook_entries, [:entry_id])

    create table(:user_search_histories, primary_key: false) do
      add :id, :binary_id, primary_key: true
      add :user_id, :binary_id, null: false
      add :query_text, :text, null: false
      add :entry_id, references(:lexicon_entries, type: :binary_id, on_delete: :nilify_all)
      add :searched_at, :utc_datetime_usec, null: false
    end

    create index(:user_search_histories, [:user_id])
    create index(:user_search_histories, [:searched_at])

    create table(:service_clients, primary_key: false) do
      add :id, :binary_id, primary_key: true
      add :name, :string, null: false
      add :client_key, :string, null: false
      add :secret_hash, :string, null: false
      add :scopes, {:array, :string}, null: false, default: []
      add :active, :boolean, null: false, default: true
      add :revoked_at, :utc_datetime_usec

      timestamps(type: :utc_datetime_usec)
    end

    create unique_index(:service_clients, [:client_key])

    create table(:audit_logs, primary_key: false) do
      add :id, :binary_id, primary_key: true
      add :actor_id, :binary_id
      add :actor_type, :string, null: false, default: "user"
      add :action, :string, null: false
      add :resource_type, :string
      add :resource_id, :binary_id
      add :metadata, :map, null: false, default: %{}

      timestamps(type: :utc_datetime_usec, updated_at: false)
    end

    create index(:audit_logs, [:actor_id])
    create index(:audit_logs, [:action])
    create index(:audit_logs, [:resource_type, :resource_id])
  end
end
