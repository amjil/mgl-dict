defmodule Mdictionary.LexiconRelationsTest do
  use Mdictionary.DataCase, async: true

  alias Mdictionary.Lexicon
  alias Mdictionary.Sources

  setup do
    Lexicon.ensure_part_of_speech!("noun")

    {:ok, source} =
      Sources.create_source(%{
        name: "Rel Source",
        source_type: "test",
        license_code: "CC-BY-4.0"
      })

    {:ok, a} =
      Lexicon.create_entry(%{
        entry_code: "rel-a",
        lemma_text: "ᠠ",
        definition_text: "a",
        part_of_speech: "noun",
        source_id: source.id
      })

    {:ok, b} =
      Lexicon.create_entry(%{
        entry_code: "rel-b",
        lemma_text: "ᠪ",
        definition_text: "b",
        part_of_speech: "noun",
        source_id: source.id
      })

    %{a: a, b: b}
  end

  test "add example, etymology, synonym relation", %{a: a, b: b} do
    assert {:ok, ex} = Lexicon.add_example(a.id, %{sentence_text: "ᠠ ᠵᠢᠰᠢᠶ᠎ᠡ"})
    assert ex.sentence_text == "ᠠ ᠵᠢᠰᠢᠶ᠎ᠡ"

    assert {:ok, et} = Lexicon.add_etymology(a.id, %{etymology_text: "ᠢᠵᠠᠭᠤᠷ"})
    assert et.etymology_text == "ᠢᠵᠠᠭᠤᠷ"

    assert {:ok, rel} =
             Lexicon.add_relation(a.id, %{
               target_entry_id: b.id,
               relation_type: "synonym"
             })

    assert rel.is_symmetric == true

    relations = Lexicon.relations_for(a.id, "synonym")
    assert length(relations) == 1
  end
end
