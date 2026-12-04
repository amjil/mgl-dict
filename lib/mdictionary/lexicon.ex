defmodule Mdictionary.Lexicon do
  @moduledoc """
  Public facade for lexicon entries, senses, child records, and review workflow.

  Implementation lives in `Mdictionary.Lexicon.{Support, Entries, Workflow, Senses, Children}`;
  see those modules for option documentation.
  """

  alias Mdictionary.Lexicon.{Children, Entries, Senses, Support, Workflow}

  ## Parts of speech & grammatical tags
  defdelegate list_parts_of_speech, to: Support
  defdelegate get_part_of_speech_by_code(code), to: Support
  defdelegate ensure_part_of_speech!(code, attrs \\ %{}), to: Support
  defdelegate list_grammatical_tags, to: Support
  defdelegate ensure_grammatical_tag!(code, attrs \\ %{}), to: Support

  ## Entries
  defdelegate list_entries(opts \\ []), to: Entries
  defdelegate count_entries(opts \\ []), to: Entries
  defdelegate entry_status_counts, to: Entries
  defdelegate list_entries_paginated(opts \\ []), to: Entries
  defdelegate get_entry(id), to: Entries
  defdelegate get_entry!(id), to: Entries
  defdelegate get_published_entry(id), to: Entries
  defdelegate create_entry(attrs, opts \\ []), to: Entries
  defdelegate update_entry(entry, attrs, opts \\ []), to: Entries
  defdelegate change_entry(entry, attrs \\ %{}), to: Entries
  defdelegate primary_lemma(entry), to: Entries
  defdelegate list_published_target_codes(opts \\ []), to: Entries
  defdelegate search_relation_targets(query_text \\ "", opts \\ []), to: Entries
  defdelegate list_featured_published_entries(opts \\ []), to: Entries
  defdelegate random_published_entry_id(opts \\ []), to: Entries

  ## Review workflow & revisions
  defdelegate submit_for_review(entry, opts \\ []), to: Workflow
  defdelegate approve_entry(entry, opts \\ []), to: Workflow
  defdelegate reject_entry(entry, opts \\ []), to: Workflow
  defdelegate list_review_tasks(opts \\ []), to: Workflow
  defdelegate list_review_tasks_paginated(opts \\ []), to: Workflow
  defdelegate list_revisions(entry_id, opts \\ []), to: Workflow

  ## Definitions (multi-sense editing)
  defdelegate add_definition(entry_id, attrs, opts \\ []), to: Senses
  defdelegate update_definition(id, attrs, opts \\ []), to: Senses
  defdelegate delete_definition(id, opts \\ []), to: Senses

  ## Child records & relations
  defdelegate relations_for(entry_id, type \\ nil), to: Children
  defdelegate public_relations_for(entry_id, type \\ nil), to: Children

  defdelegate add_written_form(lemma_id, attrs), to: Children
  defdelegate approve_written_form(id, opts \\ []), to: Children
  defdelegate delete_written_form(id, opts \\ []), to: Children

  defdelegate add_morphological_form(lemma_id, attrs), to: Children
  defdelegate approve_morphological_form(id, opts \\ []), to: Children
  defdelegate delete_morphological_form(id, opts \\ []), to: Children

  defdelegate add_pronunciation(lemma_id, attrs), to: Children
  defdelegate approve_pronunciation(id, opts \\ []), to: Children
  defdelegate delete_pronunciation(id, opts \\ []), to: Children

  defdelegate add_example(entry_id, attrs), to: Children
  defdelegate approve_example(id, opts \\ []), to: Children
  defdelegate delete_example(id, opts \\ []), to: Children

  defdelegate add_etymology(entry_id, attrs), to: Children
  defdelegate approve_etymology(id, opts \\ []), to: Children
  defdelegate delete_etymology(id, opts \\ []), to: Children

  defdelegate add_relation(source_entry_id, attrs), to: Children
  defdelegate approve_relation(id, opts \\ []), to: Children
  defdelegate delete_relation(id, opts \\ []), to: Children
end
