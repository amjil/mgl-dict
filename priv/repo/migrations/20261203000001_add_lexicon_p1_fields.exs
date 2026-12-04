defmodule Mdictionary.Repo.Migrations.AddLexiconP1Fields do
  use Ecto.Migration

  def change do
    alter table(:definitions) do
      add :source_id, references(:lexicon_sources, type: :binary_id, on_delete: :restrict)
    end

    create index(:definitions, [:source_id])

    alter table(:examples) do
      add :definition_id, references(:definitions, type: :binary_id, on_delete: :restrict)
    end

    create index(:examples, [:definition_id])

    alter table(:pronunciations) do
      add :review_status, :string, null: false, default: "pending"
    end

    create index(:pronunciations, [:review_status])
  end
end
