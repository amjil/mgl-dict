defmodule Mdictionary.LexiconTest do
  use Mdictionary.DataCase, async: true

  alias Mdictionary.Lexicon
  alias Mdictionary.Sources
  alias Mdictionary.Workers.IndexEntry

  setup do
    Lexicon.ensure_part_of_speech!("noun", %{label_en: "noun"})

    {:ok, source} =
      Sources.create_source(%{
        name: "Test Source",
        source_type: "test",
        license_code: "CC-BY-4.0",
        commercial_use_allowed: true,
        modification_allowed: true,
        redistribution_allowed: true,
        attribution_required: true
      })

    %{source: source}
  end

  test "create draft entry with lemma and definition", %{source: source} do
    assert {:ok, entry} =
             Lexicon.create_entry(%{
               entry_code: "test-1",
               lemma_text: "ᠨᠣᠮ",
               definition_text: "ᠨᠣᠮ ᠪᠢᠴᠢᠭ",
               part_of_speech: "noun",
               source_id: source.id
             })

    assert entry.status == "draft"
    assert hd(entry.lemmas).lemma_text == "ᠨᠣᠮ"
    assert hd(entry.definitions).definition_text == "ᠨᠣᠮ ᠪᠢᠴᠢᠭ"
  end

  test "create_entry supports preload: false and submit_for_review: true in one tx", %{
    source: source
  } do
    assert {:ok, entry} =
             Lexicon.create_entry(
               %{
                 entry_code: "test-fast-submit",
                 lemma_text: "ᠭᠠᠯ",
                 definition_text: "fire",
                 part_of_speech: "noun",
                 source_id: source.id
               },
               preload: false,
               submit_for_review: true
             )

    assert entry.status == "pending_review"
    assert not Ecto.assoc_loaded?(entry.lemmas)

    loaded = Lexicon.get_entry!(entry.id)
    assert loaded.status == "pending_review"
    assert length(Lexicon.list_revisions(entry.id)) == 1
  end

  test "workflow draft -> pending -> published", %{source: source} do
    {:ok, entry} =
      Lexicon.create_entry(%{
        entry_code: "test-flow",
        lemma_text: "ᠮᠣᠷᠢ",
        definition_text: "ᠮᠣᠷᠢ",
        part_of_speech: "noun",
        source_id: source.id
      })

    assert {:ok, entry} = Lexicon.submit_for_review(entry)
    assert entry.status == "pending_review"

    assert {:ok, entry} = Lexicon.approve_entry(entry)
    assert entry.status == "published"
    assert entry.is_verified
    assert entry.published_at
    assert_enqueued(worker: IndexEntry, args: %{"entry_id" => entry.id})
  end

  test "editing a published entry preserves lemma, definition, source and enqueues reindex", %{
    source: source
  } do
    {:ok, other_source} =
      Sources.create_source(%{
        name: "Second Licensed Source",
        source_type: "test",
        license_code: "CC-BY-4.0"
      })

    {:ok, entry} =
      Lexicon.create_entry(%{
        entry_code: "test-pub-edit",
        lemma_text: "ᠨᠣᠮ",
        definition_text: "old definition",
        part_of_speech: "noun",
        source_id: source.id
      })

    {:ok, entry} = Lexicon.submit_for_review(entry)
    {:ok, published} = Lexicon.approve_entry(entry)

    assert {:ok, updated} =
             Lexicon.update_entry(published, %{
               lemma_text: "ᠨᠣᠮ᠎ᠠ",
               definition_text: "updated definition",
               part_of_speech: "verb",
               source_id: other_source.id
             })

    assert updated.status == "pending_review"
    assert Lexicon.primary_lemma(updated).lemma_text == "ᠨᠣᠮ᠎ᠠ"
    assert hd(updated.definitions).definition_text == "updated definition"
    assert hd(updated.definitions).part_of_speech.code == "verb"
    assert hd(updated.definitions).source_id == other_source.id
    assert Enum.any?(updated.entry_sources, &(&1.source_id == other_source.id))
    assert_enqueued(worker: IndexEntry, args: %{"entry_id" => updated.id})
  end

  test "update_entry syncs entry_sources so a draft can add a licensed source later", %{
    source: source
  } do
    {:ok, entry} =
      Lexicon.create_entry(%{
        entry_code: "test-add-source",
        lemma_text: "ᠤᠰᠤ",
        definition_text: "water",
        part_of_speech: "noun"
      })

    {:ok, entry} = Lexicon.update_entry(entry, %{source_id: source.id})
    {:ok, entry} = Lexicon.submit_for_review(entry)
    assert {:ok, published} = Lexicon.approve_entry(entry)
    assert published.status == "published"
  end

  test "stale struct cannot double-approve or bypass state machine", %{source: source} do
    {:ok, entry} =
      Lexicon.create_entry(%{
        entry_code: "test-stale-approve",
        lemma_text: "ᠰᠠᠷᠠ",
        definition_text: "moon",
        part_of_speech: "noun",
        source_id: source.id
      })

    {:ok, pending} = Lexicon.submit_for_review(entry)
    assert {:ok, _published} = Lexicon.approve_entry(pending)

    # Calling approve/reject with the stale pending struct must fail under FOR UPDATE lock
    assert {:error, :invalid_status} = Lexicon.approve_entry(pending)
    assert {:error, :invalid_status} = Lexicon.reject_entry(pending)
  end

  test "ensure_part_of_speech! and ensure_grammatical_tag! are idempotent inside transactions" do
    {:ok, {pos1, pos2, tag1, tag2}} =
      Repo.transaction(fn ->
        p1 = Lexicon.ensure_part_of_speech!("particle", %{label_en: "particle"})
        p2 = Lexicon.ensure_part_of_speech!("particle", %{label_en: "particle"})
        t1 = Lexicon.ensure_grammatical_tag!("dat", %{label_en: "dative"})
        t2 = Lexicon.ensure_grammatical_tag!("dat", %{label_en: "dative"})
        {p1, p2, t1, t2}
      end)

    assert pos1.id == pos2.id
    assert tag1.id == tag2.id
  end

  test "cannot publish without clear license" do
    {:ok, bad_source} =
      Sources.create_source(%{
        name: "Unknown License",
        source_type: "test",
        license_code: "unknown"
      })

    {:ok, entry} =
      Lexicon.create_entry(%{
        entry_code: "test-bad-license",
        lemma_text: "ᠠ",
        definition_text: "ᠠ",
        part_of_speech: "noun",
        source_id: bad_source.id
      })

    {:ok, entry} = Lexicon.submit_for_review(entry)
    assert {:error, {:quality_failed, issues}} = Lexicon.approve_entry(entry)
    assert Enum.any?(issues, &(&1.code == :invalid_source_license))
  end
end
