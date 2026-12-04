defmodule Mdictionary.PublicVisibilityTest do
  use Mdictionary.DataCase, async: true

  alias Mdictionary.Lexicon
  alias Mdictionary.Sources

  setup do
    Lexicon.ensure_part_of_speech!("noun")

    {:ok, source} =
      Sources.create_source(%{
        name: "Visibility Source",
        source_type: "test",
        license_code: "CC-BY-4.0"
      })

    {:ok, a} =
      Lexicon.create_entry(%{
        entry_code: "vis-a",
        lemma_text: "ᠠ",
        definition_text: "a",
        part_of_speech: "noun",
        source_id: source.id
      })

    {:ok, b} =
      Lexicon.create_entry(%{
        entry_code: "vis-b",
        lemma_text: "ᠪ",
        definition_text: "b",
        part_of_speech: "noun",
        source_id: source.id
      })

    %{a: a, b: b}
  end

  defp publish(entry_id) do
    entry = Lexicon.get_entry!(entry_id)
    {:ok, entry} = Lexicon.submit_for_review(entry)
    {:ok, published} = Lexicon.approve_entry(entry)
    published
  end

  describe "get_published_entry/1" do
    test "entry approval also approves its own examples and etymologies", %{a: a} do
      {:ok, _ex} = Lexicon.add_example(a.id, %{sentence_text: "ᠠ ᠵᠢᠰᠢᠶ᠎ᠡ"})
      {:ok, _et} = Lexicon.add_etymology(a.id, %{etymology_text: "ᠢᠵᠠᠭᠤᠷ"})

      publish(a.id)
      entry = Lexicon.get_published_entry(a.id)

      assert [%{review_status: "approved"}] = entry.examples
      assert [%{review_status: "approved"}] = entry.etymologies
    end

    test "pending morphological forms are hidden until approved", %{a: a} do
      lemma = Lexicon.primary_lemma(a)
      {:ok, morph} = Lexicon.add_morphological_form(lemma.id, %{form_text: "ᠠᠨ"})

      publish(a.id)
      entry = Lexicon.get_published_entry(a.id)
      assert [%{morphological_forms: []}] = entry.lemmas

      {:ok, _} = Lexicon.approve_morphological_form(morph.id)
      entry = Lexicon.get_published_entry(a.id)
      assert [%{morphological_forms: [%{id: id}]}] = entry.lemmas
      assert id == morph.id
    end

    test "examples added after publication stay hidden until approved", %{a: a} do
      publish(a.id)

      {:ok, ex} = Lexicon.add_example(a.id, %{sentence_text: "ᠵᠢᠰᠢᠶ᠎ᠡ"})
      assert Lexicon.get_published_entry(a.id).examples == []

      {:ok, _} = Lexicon.approve_example(ex.id)
      assert [%{id: id}] = Lexicon.get_published_entry(a.id).examples
      assert id == ex.id
    end

    test "etymologies added after publication stay hidden until approved", %{a: a} do
      publish(a.id)

      {:ok, et} = Lexicon.add_etymology(a.id, %{etymology_text: "ᠢᠵᠠᠭᠤᠷ"})
      assert Lexicon.get_published_entry(a.id).etymologies == []

      {:ok, _} = Lexicon.approve_etymology(et.id)
      assert [%{id: id}] = Lexicon.get_published_entry(a.id).etymologies
      assert id == et.id
    end

    test "returns nil for unpublished entries", %{a: a} do
      assert Lexicon.get_published_entry(a.id) == nil
    end
  end

  describe "public_relations_for/2" do
    test "hides relations whose target is not published", %{a: a, b: b} do
      {:ok, _} = Lexicon.add_relation(a.id, %{target_entry_id: b.id, relation_type: "synonym"})

      publish(a.id)
      assert Lexicon.public_relations_for(a.id) == []

      publish(b.id)
      assert [_rel] = Lexicon.public_relations_for(a.id, "synonym")
    end

    test "hides relations until they are approved", %{a: a, b: b} do
      publish(a.id)
      publish(b.id)

      {:ok, rel} = Lexicon.add_relation(a.id, %{target_entry_id: b.id, relation_type: "antonym"})
      assert Lexicon.public_relations_for(a.id, "antonym") == []

      {:ok, _} = Lexicon.approve_relation(rel.id)
      assert [_rel] = Lexicon.public_relations_for(a.id, "antonym")
    end

    test "symmetric relations created by the other side are visible", %{a: a, b: b} do
      {:ok, _} = Lexicon.add_relation(b.id, %{target_entry_id: a.id, relation_type: "synonym"})

      publish(a.id)
      publish(b.id)

      assert [rel] = Lexicon.public_relations_for(a.id, "synonym")
      assert rel.source_entry_id == b.id
    end

    test "admin relations_for still returns every relation", %{a: a, b: b} do
      {:ok, _} = Lexicon.add_relation(a.id, %{target_entry_id: b.id, relation_type: "synonym"})

      assert [_rel] = Lexicon.relations_for(a.id, "synonym")
    end
  end
end
