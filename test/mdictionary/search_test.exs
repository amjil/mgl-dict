defmodule Mdictionary.SearchTest do
  use Mdictionary.DataCase, async: true

  alias Mdictionary.Lexicon
  alias Mdictionary.Lexicon.SearchDocument
  alias Mdictionary.MongolianSamples
  alias Mdictionary.Search
  alias Mdictionary.Search.Indexer
  alias Mdictionary.Sources
  alias Mdictionary.Workers.IndexEntry

  setup do
    Lexicon.ensure_part_of_speech!("noun", %{label_en: "noun"})
    Lexicon.ensure_grammatical_tag!("pl", %{label_en: "plural"})

    {:ok, source} =
      Sources.create_source(%{
        name: "Search Fixture Source",
        source_type: "test",
        license_code: "CC-BY-4.0"
      })

    {:ok, entry} =
      Lexicon.create_entry(%{
        entry_code: "reg-mori",
        lemma_text: MongolianSamples.mori(),
        definition_text: "ᠮᠣᠷᠢ ᠠᠮᠢᠲᠠᠨ",
        part_of_speech: "noun",
        source_id: source.id
      })

    lemma = Lexicon.primary_lemma(entry)

    {:ok, _} =
      Lexicon.add_written_form(lemma.id, %{
        form_text: "ᠮᠣᠷᠢᠨ",
        form_type: "variant"
      })

    {:ok, morph} =
      Lexicon.add_morphological_form(lemma.id, %{
        form_text: "ᠮᠣᠷᠢᠳ",
        grammatical_tag_id: Lexicon.ensure_grammatical_tag!("pl").id
      })

    {:ok, _} = Lexicon.approve_morphological_form(morph.id)
    {:ok, entry} = Lexicon.submit_for_review(entry)
    {:ok, published} = Lexicon.approve_entry(entry)
    {:ok, _} = Indexer.index_entry(published.id)

    %{entry: published, source: source, lemma: Lexicon.primary_lemma(published)}
  end

  test "exact lemma ranks above prefix", %{entry: entry} do
    {:ok, %{data: [hit | _]}} = Search.search(MongolianSamples.mori())
    assert hit.id == entry.id
    assert hit.match_type in ["exact", "nfc", "search_key"]
    assert hit.lemma == MongolianSamples.mori()
    assert hit.part_of_speech == "noun"
    assert hit.short_definition == "ᠮᠣᠷᠢ ᠠᠮᠢᠲᠠᠨ"
  end

  test "include_definitions: false omits short_definition and part_of_speech" do
    {:ok, %{data: [hit | _]}} = Search.search(MongolianSamples.mori(), include_definitions: false)
    assert is_nil(hit.short_definition)
    assert is_nil(hit.part_of_speech)
  end

  test "ZWJ query still finds lemma via search_key", %{entry: entry} do
    {:ok, %{data: data}} = Search.search(MongolianSamples.mori_with_zwj())
    assert Enum.any?(data, &(&1.id == entry.id))
  end

  test "variant form matches with match_type variant", %{entry: entry} do
    {:ok, %{data: [hit | _]}} = Search.search("ᠮᠣᠷᠢᠨ")
    assert hit.id == entry.id
    assert hit.match_type == "variant"
    assert hit.matched_form == "ᠮᠣᠷᠢᠨ"
    assert hit.lemma == MongolianSamples.mori()
  end

  test "approved morphology matches", %{entry: entry} do
    {:ok, %{data: [hit | _]}} = Search.search("ᠮᠣᠷᠢᠳ")
    assert hit.id == entry.id
    assert hit.match_type == "morphology"
  end

  test "only published entries are returned", %{source: source} do
    {:ok, draft} =
      Lexicon.create_entry(%{
        entry_code: "reg-draft",
        lemma_text: "ᠳᠠᠷᠠᠭᠤᠯ",
        definition_text: "draft",
        part_of_speech: "noun",
        source_id: source.id
      })

    {:ok, %{data: data}} = Search.search("ᠳᠠᠷᠠᠭᠤᠯ")
    refute Enum.any?(data, &(&1.id == draft.id))
  end

  test "negative sample does not match mori entry", %{entry: entry} do
    {:ok, %{data: data}} = Search.search(MongolianSamples.negative_unrelated())
    refute Enum.any?(data, &(&1.id == entry.id))
  end

  test "invalid match mode returns error" do
    assert {:error, :invalid_match} = Search.search(MongolianSamples.mori(), match: "fuzzy")
  end

  test "morphology_lookup returns ranked candidates", %{entry: entry} do
    {:ok, %{data: [hit | _]}} = Search.morphology_lookup("ᠮᠣᠷᠢᠳ")
    assert hit.entry_id == entry.id
    assert hit.lemma == MongolianSamples.mori()
    assert hit.matched_form == "ᠮᠣᠷᠢᠳ"
    assert hit.grammatical_tag == "pl"
    assert hit.match_source == "morphological_form"
  end

  test "indexer rebuilds search documents without duplicates", %{entry: entry} do
    assert {:ok, count} = Indexer.index_entry(entry.id)
    assert count >= 3
    assert {:ok, ^count} = Indexer.index_entry(entry.id)

    db_count =
      Repo.aggregate(from(sd in SearchDocument, where: sd.entry_id == ^entry.id), :count)

    assert db_count == count

    assert {:ok, total} = Indexer.rebuild_all()
    assert total >= count
  end

  test "prefix match finds longer lemmas and reports has_more", %{source: source} do
    for idx <- 1..3 do
      {:ok, e} =
        Lexicon.create_entry(%{
          entry_code: "reg-morin-#{idx}",
          lemma_text: "ᠮᠣᠷᠢᠨᠤᠭ#{idx}",
          definition_text: "related #{idx}",
          part_of_speech: "noun",
          source_id: source.id
        })

      {:ok, e} = Lexicon.submit_for_review(e)
      {:ok, e} = Lexicon.approve_entry(e)
      assert_enqueued(worker: IndexEntry, args: %{"entry_id" => e.id})
      {:ok, _} = Indexer.index_entry(e.id)
    end

    {:ok, %{data: data, meta: meta}} =
      Search.search(MongolianSamples.mori(), match: "prefix", limit: 2)

    assert length(data) == 2
    assert meta.has_more == true
    assert Enum.all?(data, &(&1.match_type == "prefix"))

    {:ok, %{data: all_data, meta: all_meta}} =
      Search.search(MongolianSamples.mori(), match: "prefix", limit: 10)

    assert length(all_data) == 3
    assert all_meta.has_more == false
  end

  test "reopening a published entry enqueues reindex and removes stale search_documents", %{
    entry: entry
  } do
    {:ok, updated} =
      Lexicon.update_entry(entry, %{
        lemma_text: "ᠮᠣᠷᠢ",
        definition_text: "edited definition"
      })

    assert updated.status == "pending_review"
    assert_enqueued(worker: IndexEntry, args: %{"entry_id" => entry.id})

    {:ok, 0} = Indexer.index_entry(entry.id)

    {:ok, %{data: data}} = Search.search(MongolianSamples.mori())
    refute Enum.any?(data, &(&1.id == entry.id))
  end

  test "written forms require approval before entering search and enqueue updates on approve/delete",
       %{entry: entry, lemma: lemma} do
    {:ok, wf} = Lexicon.add_written_form(lemma.id, %{form_text: "ᠮᠣᠷᠢ᠎ᠠ", form_type: "variant"})
    assert wf.review_status == "pending"
    {:ok, _} = Indexer.index_entry(entry.id)

    # Pending written forms must never appear in public search
    {:ok, %{data: pending_hits}} = Search.search("ᠮᠣᠷᠢ᠎ᠠ")
    refute Enum.any?(pending_hits, &(&1.id == entry.id))

    {:ok, approved} = Lexicon.approve_written_form(wf.id)
    assert approved.review_status == "approved"
    assert_enqueued(worker: IndexEntry, args: %{"entry_id" => entry.id})
    {:ok, _} = Indexer.index_entry(entry.id)

    {:ok, %{data: data}} = Search.search("ᠮᠣᠷᠢ᠎ᠠ")
    assert Enum.any?(data, &(&1.id == entry.id and &1.match_type == "variant"))

    {:ok, _} = Lexicon.delete_written_form(wf.id)
    {:ok, _} = Indexer.index_entry(entry.id)

    {:ok, %{data: after_del}} = Search.search("ᠮᠣᠷᠢ᠎ᠠ")
    refute Enum.any?(after_del, &(&1.id == entry.id))
  end
end
