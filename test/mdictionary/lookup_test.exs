defmodule Mdictionary.LookupTest do
  use Mdictionary.DataCase, async: true

  alias Mdictionary.Lexicon
  alias Mdictionary.Lookup
  alias Mdictionary.Search.Indexer
  alias Mdictionary.Sources

  setup do
    Lexicon.ensure_part_of_speech!("noun", %{label_en: "noun", label_mn: "ᠨᠡᠷ᠎ᠡ ᠦᠭᠡ"})
    Lexicon.ensure_part_of_speech!("verb", %{label_en: "verb", label_mn: "ᠦᠢᠯᠡ ᠦᠭᠡ"})
    pl_tag = Lexicon.ensure_grammatical_tag!("pl", %{label_en: "plural", label_mn: "ᠣᠯᠠᠨ ᠲᠣᠭ᠎ᠠ"})

    {:ok, source} =
      Sources.create_source(%{
        name: "Lookup Fixture Source",
        source_type: "dictionary",
        license_code: "CC-BY-4.0"
      })

    # Entry 1: Traditional Mongolian with approved variant, morphology, pronunciation, examples
    {:ok, mori} =
      Lexicon.create_entry(%{
        entry_code: "lk-mori",
        lemma_text: "ᠮᠣᠷᠢ",
        definition_text: "ᠮᠣᠷᠢ ᠠᠮᠢᠲᠠᠨ",
        part_of_speech: "noun",
        source_id: source.id
      })

    {:ok, _} =
      Lexicon.add_definition(mori.id, %{
        "definition_text" => "ᠰᠢᠲᠠᠷ᠎ᠠ ᠶᠢᠨ ᠮᠣᠷᠢ",
        "part_of_speech" => "noun"
      })

    mori_lemma = Lexicon.primary_lemma(mori)

    {:ok, wf} =
      Lexicon.add_written_form(mori_lemma.id, %{form_text: "ᠮᠣᠷᠢᠨ", form_type: "variant"})

    {:ok, morph} =
      Lexicon.add_morphological_form(mori_lemma.id, %{
        form_text: "ᠮᠣᠷᠢᠳ",
        grammatical_tag_id: pl_tag.id,
        confidence: "0.950"
      })

    {:ok, _} = Lexicon.approve_morphological_form(morph.id)

    {:ok, _} =
      Lexicon.add_pronunciation(mori_lemma.id, %{
        notation: "ᠮᠣᠷᠢ",
        ipa: "mɔrʲ",
        audio_url: "https://cdn.example.com/mori.mp3"
      })

    {:ok, _} = Lexicon.add_example(mori.id, %{sentence_text: "ᠮᠣᠷᠢ ᠬᠤᠷᠳᠤᠨ ᠭᠦᠶᠦᠨ᠎ᠡ"})

    {:ok, mori} = Lexicon.submit_for_review(mori)
    {:ok, mori} = Lexicon.approve_entry(mori)
    {:ok, _} = Indexer.index_entry(mori.id)

    # Add unapproved children after publish — must stay hidden from lookup
    {:ok, _} = Lexicon.add_example(mori.id, %{sentence_text: "ᠪᠠᠲᠤᠯᠠᠭᠳᠠᠭᠠᠳᠦᠢ ᠵᠢᠰᠢᠶ᠎ᠡ"})

    {:ok, _} =
      Lexicon.add_written_form(mori_lemma.id, %{form_text: "ᠮᠣᠷᠢ᠎ᠠ", form_type: "variant"})

    # Entry 2: Cyrillic entry
    {:ok, cyrl} =
      Lexicon.create_entry(%{
        entry_code: "lk-cyrl-mori",
        lemma_text: "морь",
        script_code: "Cyrl",
        definition_text: "адуу",
        part_of_speech: "noun",
        source_id: source.id
      })

    {:ok, cyrl} = Lexicon.submit_for_review(cyrl)
    {:ok, cyrl} = Lexicon.approve_entry(cyrl)
    {:ok, _} = Indexer.index_entry(cyrl.id)

    %{source: source, mori: mori, cyrl: cyrl, wf: wf}
  end

  test "exact match strips surrounding punctuation and hydrates only approved data", %{mori: mori} do
    assert {:ok, res} = Lookup.lookup(" «ᠮᠣᠷᠢ᠃» ")

    assert res.status == "matched"
    assert res.match_type == "exact"
    assert res.query.original == "«ᠮᠣᠷᠢ᠃»"
    assert res.query.cleaned == "ᠮᠣᠷᠢ"
    assert res.query.script == "Mong"
    assert res.meta == %{total: 1, has_more: false}

    assert [item] = res.results
    assert item.entry_id == mori.id
    assert item.headword == "ᠮᠣᠷᠢ"
    assert item.script == "Mong"
    assert item.part_of_speech == "noun"
    assert item.part_of_speech_detail.label_mn == "ᠨᠡᠷ᠎ᠡ ᠦᠭᠡ"
    assert length(item.definitions) == 2
    assert [%{sentence: "ᠮᠣᠷᠢ ᠬᠤᠷᠳᠤᠨ ᠭᠦᠶᠦᠨ᠎ᠡ"}] = item.examples
    assert [%{ipa: "mɔrʲ", audio_url: "https://cdn.example.com/mori.mp3"}] = item.pronunciations
    assert item.match.type == "exact"
    assert item.match.confidence == 1.0
  end

  test "matches approved written form and ignores unapproved written form", %{mori: mori} do
    assert {:ok, res} = Lookup.lookup("ᠮᠣᠷᠢᠨ")
    assert res.status == "matched"
    assert res.match_type == "written_form"
    assert [%{entry_id: id, match: %{type: "written_form", matched_form: "ᠮᠣᠷᠢᠨ"}}] = res.results
    assert id == mori.id

    assert {:ok, unapproved} = Lookup.lookup("ᠮᠣᠷᠢ᠎ᠠ")
    assert unapproved.status == "not_found"
    assert unapproved.results == []
  end

  test "matches approved morphology and enriches grammatical tag label and confidence", %{
    mori: mori
  } do
    assert {:ok, res} = Lookup.lookup("ᠮᠣᠷᠢᠳ")
    assert res.status == "matched"
    assert res.match_type == "morphology"

    assert [item] = res.results
    assert item.entry_id == mori.id
    assert item.headword == "ᠮᠣᠷᠢ"
    assert item.match.type == "morphology"
    assert item.match.matched_form == "ᠮᠣᠷᠢᠳ"
    assert item.match.confidence == 0.95
    assert item.match.grammatical_tag == "pl"
    assert item.match.grammatical_tag_label_mn == "ᠣᠯᠠᠨ ᠲᠣᠭ᠎ᠠ"
  end

  test "returns ambiguous when multiple homographs match at the same top rank", %{source: source} do
    {:ok, homograph} =
      Lexicon.create_entry(%{
        entry_code: "lk-mori-2",
        lemma_text: "ᠮᠣᠷᠢ",
        definition_text: "ᠬᠣᠶᠠᠳᠤᠭᠠᠷ ᠤᠳᠬ᠎ᠠ",
        part_of_speech: "noun",
        source_id: source.id
      })

    {:ok, homograph} = Lexicon.submit_for_review(homograph)
    {:ok, homograph} = Lexicon.approve_entry(homograph)
    {:ok, _} = Indexer.index_entry(homograph.id)

    assert {:ok, res} = Lookup.lookup("ᠮᠣᠷᠢ")
    assert res.status == "ambiguous"
    assert res.match_type == "exact"
    assert res.meta.total == 2
  end

  test "supports Cyrillic lookup, script filtering aliases, and include_examples: false", %{
    cyrl: cyrl
  } do
    assert {:ok, res} = Lookup.lookup("морь", script: "cyrillic", include_examples: false)
    assert res.status == "matched"
    assert res.query.script == "Cyrl"
    assert [%{entry_id: id, script: "Cyrl", examples: []}] = res.results
    assert id == cyrl.id

    # Filtering by Traditional Mongolian hides Cyrillic match
    assert {:ok, filtered} = Lookup.lookup("морь", script: "traditional")
    assert filtered.status == "not_found"
    assert filtered.results == []
  end

  test "rejects empty, punctuation-only, overly long, and invalid script inputs" do
    assert {:error, :empty} = Lookup.lookup("   ")
    assert {:error, :empty} = Lookup.lookup("᠂᠃!!!")
    assert {:error, :too_long} = Lookup.lookup(String.duplicate("ᠠ", 81))
    assert {:error, :invalid_script} = Lookup.lookup("ᠮᠣᠷᠢ", script: "klingon")
  end
end
