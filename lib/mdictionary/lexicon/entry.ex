defmodule Mdictionary.Lexicon.Entry do
  use Ecto.Schema
  import Ecto.Changeset

  @primary_key {:id, :binary_id, autogenerate: true}
  @foreign_key_type :binary_id

  @statuses ~w(draft pending_review published rejected archived)
  @editable_fields [:entry_code, :difficulty_level, :frequency_rank]
  @transition_fields [:status, :is_verified, :created_by, :updated_by, :published_at, :deleted_at]

  schema "lexicon_entries" do
    field :entry_code, :string
    field :status, :string, default: "draft"
    field :difficulty_level, :integer
    field :frequency_rank, :integer
    field :is_verified, :boolean, default: false
    field :created_by, :binary_id
    field :updated_by, :binary_id
    field :published_at, :utc_datetime_usec
    field :deleted_at, :utc_datetime_usec

    has_many :lemmas, Mdictionary.Lexicon.Lemma
    has_many :definitions, Mdictionary.Lexicon.Definition
    has_many :examples, Mdictionary.Lexicon.Example
    has_many :etymologies, Mdictionary.Lexicon.Etymology
    has_many :entry_sources, Mdictionary.Lexicon.EntrySource
    has_many :revisions, Mdictionary.Lexicon.EntryRevision
    has_many :review_tasks, Mdictionary.Lexicon.ReviewTask

    timestamps(type: :utc_datetime_usec)
  end

  def statuses, do: @statuses

  @doc """
  Changeset for external/user-supplied attributes.

  Protected workflow and audit fields (`status`, `is_verified`, `published_at`,
  `deleted_at`, `created_by`, `updated_by`) are intentionally excluded to prevent
  mass assignment.
  """
  def editable_changeset(entry, attrs) do
    entry
    |> cast(attrs, @editable_fields)
    |> validate_required([:entry_code])
    |> validate_number(:difficulty_level,
      greater_than_or_equal_to: 1,
      less_than_or_equal_to: 10
    )
    |> validate_number(:frequency_rank, greater_than_or_equal_to: 1)
    |> unique_constraint(:entry_code)
  end

  @doc """
  Internal changeset for controlled workflow transitions inside `Mdictionary.Lexicon`.
  """
  def transition_changeset(entry, attrs) do
    entry
    |> cast(attrs, @transition_fields)
    |> validate_required([:status])
    |> validate_inclusion(:status, @statuses)
  end

  @doc "Alias for `editable_changeset/2` to prevent accidental mass assignment."
  def changeset(entry, attrs), do: editable_changeset(entry, attrs)
end
