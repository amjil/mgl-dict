defmodule Mdictionary.Repo.Migrations.CreateLexiconCore do
  use Ecto.Migration

  def change do
    create table(:parts_of_speech, primary_key: false) do
      add :id, :binary_id, primary_key: true
      add :code, :string, null: false
      add :label_mn, :text
      add :label_en, :string
      add :description, :text

      timestamps(type: :utc_datetime_usec, updated_at: false)
    end

    create unique_index(:parts_of_speech, [:code])

    create table(:grammatical_tags, primary_key: false) do
      add :id, :binary_id, primary_key: true
      add :code, :string, null: false
      add :label_mn, :text
      add :label_en, :string
      add :description, :text

      timestamps(type: :utc_datetime_usec, updated_at: false)
    end

    create unique_index(:grammatical_tags, [:code])

    create table(:lexicon_sources, primary_key: false) do
      add :id, :binary_id, primary_key: true
      add :name, :text, null: false
      add :source_type, :string, null: false
      add :author, :text
      add :publisher, :text
      add :publication_year, :integer
      add :license_code, :text, null: false
      add :license_url, :text
      add :commercial_use_allowed, :boolean, null: false, default: false
      add :modification_allowed, :boolean, null: false, default: false
      add :redistribution_allowed, :boolean, null: false, default: false
      add :attribution_required, :boolean, null: false, default: true
      add :metadata, :map, null: false, default: %{}

      timestamps(type: :utc_datetime_usec, updated_at: false)
    end

    create table(:lexicon_entries, primary_key: false) do
      add :id, :binary_id, primary_key: true
      add :entry_code, :string, null: false
      add :status, :string, null: false, default: "draft"
      add :difficulty_level, :smallint
      add :frequency_rank, :integer
      add :is_verified, :boolean, null: false, default: false
      add :created_by, :binary_id
      add :updated_by, :binary_id
      add :published_at, :utc_datetime_usec
      add :deleted_at, :utc_datetime_usec

      timestamps(type: :utc_datetime_usec)
    end

    create unique_index(:lexicon_entries, [:entry_code])
    create index(:lexicon_entries, [:status])
    create index(:lexicon_entries, [:deleted_at])

    create table(:lemmas, primary_key: false) do
      add :id, :binary_id, primary_key: true

      add :entry_id, references(:lexicon_entries, type: :binary_id, on_delete: :restrict),
        null: false

      add :language_code, :string, size: 16, null: false, default: "mn"
      add :script_code, :string, size: 16, null: false, default: "Mong"
      add :lemma_text, :text, null: false
      add :normalized_text, :text, null: false
      add :search_key, :text, null: false
      add :is_primary, :boolean, null: false, default: false

      timestamps(type: :utc_datetime_usec, updated_at: false)
    end

    create index(:lemmas, [:entry_id])
    create index(:lemmas, [:normalized_text])
    create index(:lemmas, [:search_key])

    create unique_index(:lemmas, [:entry_id, :language_code, :script_code, :lemma_text],
             name: :lemmas_entry_lang_script_text_index
           )

    create table(:written_forms, primary_key: false) do
      add :id, :binary_id, primary_key: true
      add :lemma_id, references(:lemmas, type: :binary_id, on_delete: :restrict), null: false
      add :form_text, :text, null: false
      add :normalized_text, :text, null: false
      add :search_key, :text, null: false
      add :form_type, :string, size: 32, null: false, default: "variant"
      add :is_preferred, :boolean, null: false, default: false

      timestamps(type: :utc_datetime_usec, updated_at: false)
    end

    create index(:written_forms, [:lemma_id])
    create index(:written_forms, [:normalized_text])
    create index(:written_forms, [:search_key])

    create table(:pronunciations, primary_key: false) do
      add :id, :binary_id, primary_key: true
      add :lemma_id, references(:lemmas, type: :binary_id, on_delete: :restrict), null: false
      add :notation, :text
      add :ipa, :text
      add :audio_url, :text
      add :notes, :text

      timestamps(type: :utc_datetime_usec, updated_at: false)
    end

    create index(:pronunciations, [:lemma_id])

    create table(:definitions, primary_key: false) do
      add :id, :binary_id, primary_key: true

      add :entry_id, references(:lexicon_entries, type: :binary_id, on_delete: :restrict),
        null: false

      add :part_of_speech_id, references(:parts_of_speech, type: :binary_id, on_delete: :restrict)
      add :definition_text, :text, null: false
      add :definition_language_code, :string, size: 16, null: false, default: "mn"
      add :definition_type, :string, size: 32, null: false, default: "general"
      add :sense_number, :integer, null: false, default: 1
      add :usage_note, :text
      add :status, :string, null: false, default: "draft"

      timestamps(type: :utc_datetime_usec)
    end

    create index(:definitions, [:entry_id])
    create index(:definitions, [:part_of_speech_id])

    create table(:morphological_forms, primary_key: false) do
      add :id, :binary_id, primary_key: true
      add :lemma_id, references(:lemmas, type: :binary_id, on_delete: :restrict), null: false
      add :form_text, :text, null: false
      add :normalized_text, :text, null: false
      add :search_key, :text, null: false

      add :grammatical_tag_id,
          references(:grammatical_tags, type: :binary_id, on_delete: :restrict)

      add :segmentation, :map
      add :source_id, references(:lexicon_sources, type: :binary_id, on_delete: :restrict)
      add :confidence, :decimal, precision: 4, scale: 3
      add :review_status, :string, null: false, default: "pending"

      timestamps(type: :utc_datetime_usec, updated_at: false)
    end

    create index(:morphological_forms, [:lemma_id])
    create index(:morphological_forms, [:normalized_text])
    create index(:morphological_forms, [:search_key])
    create index(:morphological_forms, [:review_status])

    create table(:examples, primary_key: false) do
      add :id, :binary_id, primary_key: true

      add :entry_id, references(:lexicon_entries, type: :binary_id, on_delete: :restrict),
        null: false

      add :sentence_text, :text, null: false
      add :translation_text, :text
      add :language_code, :string, size: 16, null: false, default: "mn"
      add :usage_context, :string, size: 64
      add :source_id, references(:lexicon_sources, type: :binary_id, on_delete: :restrict)
      add :review_status, :string, null: false, default: "pending"

      timestamps(type: :utc_datetime_usec, updated_at: false)
    end

    create index(:examples, [:entry_id])

    create table(:lexical_relations, primary_key: false) do
      add :id, :binary_id, primary_key: true

      add :source_entry_id, references(:lexicon_entries, type: :binary_id, on_delete: :restrict),
        null: false

      add :target_entry_id, references(:lexicon_entries, type: :binary_id, on_delete: :restrict),
        null: false

      add :relation_type, :string, null: false
      add :is_symmetric, :boolean, null: false, default: false
      add :source_id, references(:lexicon_sources, type: :binary_id, on_delete: :restrict)
      add :review_status, :string, null: false, default: "pending"

      timestamps(type: :utc_datetime_usec, updated_at: false)
    end

    create index(:lexical_relations, [:source_entry_id])
    create index(:lexical_relations, [:target_entry_id])
    create index(:lexical_relations, [:relation_type])

    create table(:etymologies, primary_key: false) do
      add :id, :binary_id, primary_key: true

      add :entry_id, references(:lexicon_entries, type: :binary_id, on_delete: :restrict),
        null: false

      add :etymology_text, :text, null: false
      add :language_code, :string, size: 16, null: false, default: "mn"
      add :source_id, references(:lexicon_sources, type: :binary_id, on_delete: :restrict)
      add :review_status, :string, null: false, default: "pending"

      timestamps(type: :utc_datetime_usec, updated_at: false)
    end

    create index(:etymologies, [:entry_id])

    create table(:entry_sources, primary_key: false) do
      add :id, :binary_id, primary_key: true

      add :entry_id, references(:lexicon_entries, type: :binary_id, on_delete: :restrict),
        null: false

      add :source_id, references(:lexicon_sources, type: :binary_id, on_delete: :restrict),
        null: false

      add :source_reference, :text
      add :source_definition, :text
      add :confidence, :decimal, precision: 4, scale: 3

      timestamps(type: :utc_datetime_usec, updated_at: false)
    end

    create unique_index(:entry_sources, [:entry_id, :source_id])

    create table(:entry_revisions, primary_key: false) do
      add :id, :binary_id, primary_key: true

      add :entry_id, references(:lexicon_entries, type: :binary_id, on_delete: :restrict),
        null: false

      add :revision_number, :integer, null: false
      add :snapshot, :map, null: false, default: %{}
      add :change_summary, :text
      add :changed_by, :binary_id

      timestamps(type: :utc_datetime_usec, updated_at: false)
    end

    create unique_index(:entry_revisions, [:entry_id, :revision_number])

    create table(:review_tasks, primary_key: false) do
      add :id, :binary_id, primary_key: true

      add :entry_id, references(:lexicon_entries, type: :binary_id, on_delete: :restrict),
        null: false

      add :revision_id, references(:entry_revisions, type: :binary_id, on_delete: :restrict)
      add :status, :string, null: false, default: "pending"
      add :assigned_to, :binary_id
      add :reviewed_by, :binary_id
      add :review_comment, :text
      add :reviewed_at, :utc_datetime_usec

      timestamps(type: :utc_datetime_usec, updated_at: false)
    end

    create index(:review_tasks, [:entry_id])
    create index(:review_tasks, [:status])

    create table(:import_batches, primary_key: false) do
      add :id, :binary_id, primary_key: true
      add :name, :text, null: false
      add :format, :string, null: false
      add :source_id, references(:lexicon_sources, type: :binary_id, on_delete: :restrict)
      add :status, :string, null: false, default: "pending"
      add :file_path, :text
      add :stats, :map, null: false, default: %{}
      add :created_by, :binary_id

      timestamps(type: :utc_datetime_usec)
    end

    create table(:import_records, primary_key: false) do
      add :id, :binary_id, primary_key: true

      add :batch_id, references(:import_batches, type: :binary_id, on_delete: :delete_all),
        null: false

      add :row_number, :integer
      add :payload, :map, null: false, default: %{}
      add :status, :string, null: false, default: "pending"
      add :error_message, :text
      add :entry_id, references(:lexicon_entries, type: :binary_id, on_delete: :nilify_all)

      timestamps(type: :utc_datetime_usec, updated_at: false)
    end

    create index(:import_records, [:batch_id])
    create index(:import_records, [:status])

    create table(:search_documents, primary_key: false) do
      add :id, :binary_id, primary_key: true

      add :entry_id, references(:lexicon_entries, type: :binary_id, on_delete: :delete_all),
        null: false

      add :lemma_text, :text
      add :search_key, :text
      add :normalized_text, :text
      add :match_kind, :string, null: false, default: "lemma"
      add :payload, :map, null: false, default: %{}

      timestamps(type: :utc_datetime_usec)
    end

    create index(:search_documents, [:entry_id])
    create index(:search_documents, [:search_key])
    create index(:search_documents, [:normalized_text])
  end
end
