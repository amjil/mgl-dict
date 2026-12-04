defmodule Mdictionary.Repo.Migrations.OptimizeSearchIndexesAndConstraints do
  use Ecto.Migration

  def change do
    # Enable pg_trgm for substring definition search
    execute "CREATE EXTENSION IF NOT EXISTS pg_trgm", ""

    # Support LIKE 'prefix%' regardless of DB collation
    execute "CREATE INDEX lemmas_search_key_pattern_idx ON lemmas (search_key text_pattern_ops)",
            "DROP INDEX lemmas_search_key_pattern_idx"

    execute "CREATE INDEX lemmas_normalized_text_pattern_idx ON lemmas (normalized_text text_pattern_ops)",
            "DROP INDEX lemmas_normalized_text_pattern_idx"

    # Support duplicate lemma checks and exact lookups
    create index(:lemmas, [:language_code, :script_code, :lemma_text],
             name: :lemmas_lang_script_text_idx
           )

    # Partial index matching the hottest filter across Search and public Entry API
    create index(:lexicon_entries, [:id],
             where: "status = 'published' AND deleted_at IS NULL",
             name: :lexicon_entries_published_id_idx
           )

    # Enforce unique sense numbers per entry
    create unique_index(:definitions, [:entry_id, :sense_number])

    # GIN trigram index for definition substring search
    execute "CREATE INDEX definitions_text_trgm_idx ON definitions USING gin (definition_text gin_trgm_ops)",
            "DROP INDEX definitions_text_trgm_idx"

    # Denormalized fields on search_documents for unified single-table search
    alter table(:search_documents) do
      add :form_text, :text
      add :script_code, :string, size: 16
      add :is_verified, :boolean, null: false, default: false
      add :part_of_speech, :string
      add :short_definition, :text
    end

    create index(:search_documents, [:search_key, :match_kind],
             name: :search_documents_search_key_match_kind_idx
           )

    execute "CREATE INDEX search_documents_search_key_pattern_idx ON search_documents (search_key text_pattern_ops)",
            "DROP INDEX search_documents_search_key_pattern_idx"

    execute "CREATE INDEX search_documents_normalized_text_pattern_idx ON search_documents (normalized_text text_pattern_ops)",
            "DROP INDEX search_documents_normalized_text_pattern_idx"

    # Composite indexes for paginated import record queries and batch commits
    create index(:import_records, [:batch_id, :row_number], name: :import_records_batch_row_idx)

    create index(:import_records, [:batch_id, :status, :row_number],
             name: :import_records_batch_status_row_idx
           )
  end
end
