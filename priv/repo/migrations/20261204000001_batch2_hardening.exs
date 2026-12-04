defmodule Mdictionary.Repo.Migrations.Batch2Hardening do
  use Ecto.Migration

  def up do
    alter table(:written_forms) do
      add :review_status, :string, null: false, default: "pending"
    end

    create index(:written_forms, [:review_status])

    # Preserve public visibility for existing written forms on already-published entries.
    execute """
    UPDATE written_forms wf
    SET review_status = 'approved'
    FROM lemmas l
    JOIN lexicon_entries e ON e.id = l.entry_id
    WHERE wf.lemma_id = l.id
      AND e.status = 'published'
      AND e.deleted_at IS NULL
    """

    # Enforce at most one primary lemma per (entry, language, script).
    create unique_index(:lemmas, [:entry_id, :language_code, :script_code],
             where: "is_primary = TRUE",
             name: :lemmas_one_primary_per_language_script
           )
  end

  def down do
    drop_if_exists unique_index(:lemmas, [:entry_id, :language_code, :script_code],
                     name: :lemmas_one_primary_per_language_script
                   )

    drop_if_exists index(:written_forms, [:review_status])

    alter table(:written_forms) do
      remove :review_status
    end
  end
end
